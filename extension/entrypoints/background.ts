import { askNotebook, askPage, capturePage, captureSelection, captureYouTube, cleanUrl, describe, isYouTube, notebooks, summarize, type Notebook } from "@/src/api"
import { readPage, readTab } from "@/src/extract"
import { scopeOf, writeJob, type Job, type JobRequest } from "@/src/jobs"

// The background: right-click menus per notebook, the captures they trigger, the long jobs (summarize, ask) that
// must outlive a popup, and opening the persistent panel. On Chromium this is a service worker, on Gecko an event
// page; both forget their variables between events, so nothing lives here between calls except what is re-read
// from the app or storage.

const MENU = {
  page: "lb-page",
  selection: "lb-selection",
  link: "lb-link",
  summarize: "lb-summarize",
  open: "lb-open",
} as const

export default defineBackground(() => {
  browser.runtime.onInstalled.addListener(() => void buildMenus())
  browser.runtime.onStartup.addListener(() => void buildMenus())

  browser.runtime.onMessage.addListener((message: { type?: string; request?: JobRequest; windowId?: number }, _sender, sendResponse) => {
    switch (message?.type) {
      case "refreshMenus":
        void buildMenus()
        return false
      case "startJob": {
        if (!message.request) return false
        const id = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`
        void runJob(id, message.request)
        sendResponse({ id })
        return true
      }
      case "openPanel":
        void openPanel(message.windowId)
        return false
      default:
        return false
    }
  })

  browser.contextMenus.onClicked.addListener((info, tab) => {
    void onMenu(info, tab)
  })
})

// MARK: jobs

async function runJob(id: string, request: JobRequest) {
  const job: Job = { id, request, scope: scopeOf(request), status: "running", startedAt: Date.now() }
  await writeJob(job)
  try {
    if (request.kind === "summarize") {
      const tab = await browser.tabs.get(request.tabId)
      const page = await readTab(tab)
      if (page.content.length < 200) throw new Error("There is not enough text on this page to summarize.")
      job.summary = await summarize({ url: cleanUrl(request.url), title: page.title || request.title, content: page.content })
    } else if (request.about === "page") {
      if (request.tabId === undefined) throw new Error("No page is open.")
      const tab = await browser.tabs.get(request.tabId)
      const page = await readTab(tab)
      job.answer = await askPage({ question: request.question, url: cleanUrl(request.url || tab.url || ""), title: page.title || request.title || "", text: page.content })
    } else {
      job.answer = await askNotebook({ notebook: request.notebook, question: request.question })
    }
    job.status = "done"
  } catch (e) {
    job.status = "error"
    job.error = describe(e).message
  }
  job.finishedAt = Date.now()
  await writeJob(job)
}

// MARK: menus

async function buildMenus() {
  await browser.contextMenus.removeAll()
  browser.contextMenus.create({ id: MENU.page, title: "Save page to LocalBook", contexts: ["page"] })
  browser.contextMenus.create({ id: MENU.selection, title: "Save selection to LocalBook", contexts: ["selection"] })
  browser.contextMenus.create({ id: MENU.link, title: "Save link to LocalBook", contexts: ["link"] })

  let list: Notebook[] = []
  try {
    list = await notebooks()
  } catch {
    // The app is not running or not yet connected: the parents stay, with one line that says so.
  }
  if (list.length === 0) {
    for (const parent of [MENU.page, MENU.selection, MENU.link]) {
      browser.contextMenus.create({ id: `${parent}:none`, parentId: parent, title: "Open LocalBook on this Mac first", enabled: false, contexts: contextsOf(parent) })
    }
  }
  for (const nb of list) {
    const title = nb.source_count === 1 ? `${nb.name} (1 source)` : `${nb.name} (${nb.source_count} sources)`
    for (const parent of [MENU.page, MENU.selection, MENU.link]) {
      browser.contextMenus.create({ id: `${parent}:${nb.id}`, parentId: parent, title, contexts: contextsOf(parent) })
    }
  }
  browser.contextMenus.create({ id: `${MENU.page}:sep`, parentId: MENU.page, type: "separator", contexts: ["page"] })
  browser.contextMenus.create({ id: MENU.summarize, parentId: MENU.page, title: "Summarize this page", contexts: ["page"] })
  browser.contextMenus.create({ id: MENU.open, parentId: MENU.page, title: "Open LocalBook Companion", contexts: ["page"] })
}

type Contexts = NonNullable<Parameters<typeof browser.contextMenus.create>[0]["contexts"]>

function contextsOf(parent: string): Contexts {
  if (parent === MENU.selection) return ["selection"]
  if (parent === MENU.link) return ["link"]
  return ["page"]
}

async function onMenu(info: Browser.contextMenus.OnClickData, tab?: Browser.tabs.Tab) {
  const id = String(info.menuItemId)
  if (id === MENU.open) return openPanel(tab?.windowId)
  if (id === MENU.summarize) {
    // The summary runs here and lands in the panel, whichever surface is opened next.
    if (tab?.id && tab.url) {
      const jobId = `${Date.now().toString(36)}-menu`
      void runJob(jobId, { kind: "summarize", tabId: tab.id, url: tab.url, title: tab.title || "" })
      notify("Summarizing… open LocalBook Companion to read it.")
    }
    return openPanel(tab?.windowId)
  }
  const [parent, notebook] = id.split(":")
  if (!notebook || notebook === "none" || notebook === "sep") return
  try {
    if (parent === MENU.selection && info.selectionText) {
      const r = await captureSelection({ url: info.pageUrl || tab?.url || "", title: tab?.title || "", text: info.selectionText, notebook })
      notify(r.success ? "Selection saved to LocalBook." : r.error || "LocalBook could not save the selection.")
    } else if (parent === MENU.link && info.linkUrl) {
      // The app fetches the address itself (a thin capture makes it load the page), so a link saves without opening it.
      const r = isYouTube(info.linkUrl)
        ? await captureYouTube({ url: info.linkUrl, notebook })
        : await capturePage({ url: info.linkUrl, title: "", content: "", notebook })
      notify(r.success ? `Saved: ${r.title || info.linkUrl}` : r.error || "LocalBook could not save that link.")
    } else if (parent === MENU.page && tab?.id && tab.url) {
      if (isYouTube(tab.url)) {
        const r = await captureYouTube({ url: tab.url, notebook })
        notify(r.success ? `Video saved: ${r.title || tab.title || ""}` : r.error || "LocalBook could not save the video.")
        return
      }
      let content = ""
      try {
        const results = await browser.scripting.executeScript({ target: { tabId: tab.id }, func: readPage })
        content = (results[0]?.result as { content?: string } | undefined)?.content || ""
      } catch {
        // No site access on this page: the app loads the address itself.
      }
      const r = await capturePage({ url: tab.url, title: tab.title || "", content, notebook })
      notify(r.success ? (r.word_count ? `Saved ${r.word_count.toLocaleString()} words to LocalBook.` : "Page saved to LocalBook.") : r.error || "LocalBook could not save the page.")
    }
  } catch (e) {
    notify(describe(e).message)
  }
}

/** The persistent surface: Chromium's side panel, Gecko's sidebar. Must run inside a user gesture on both. */
async function openPanel(windowId?: number) {
  const b = browser as unknown as {
    sidePanel?: { open(o: { windowId: number }): Promise<void> }
    sidebarAction?: { open(): Promise<void> }
  }
  try {
    if (b.sidePanel) {
      const id = windowId ?? (await browser.windows.getCurrent()).id
      if (id !== undefined) await b.sidePanel.open({ windowId: id })
    } else if (b.sidebarAction) await b.sidebarAction.open()
  } catch {
    // Not from a user gesture: the toolbar icon's popup has the same button.
  }
}

function notify(message: string) {
  browser.notifications
    .create("localbook", { type: "basic", iconUrl: browser.runtime.getURL("/icon/128.png"), title: "LocalBook", message: message.length > 160 ? message.slice(0, 157) + "…" : message })
    .catch(() => {})
}
