import { capturePage, captureSelection, captureYouTube, describe, isYouTube, notebooks, type Notebook } from "@/src/api"
import { readPage } from "@/src/extract"

// The background: right-click menus per notebook, the captures they trigger, and opening the panel. On Chromium this
// is a service worker, on Gecko an event page; both forget their variables between events, so nothing lives here
// between calls except what is re-read from the app or storage.

const MENU = {
  page: "lb-page",
  selection: "lb-selection",
  link: "lb-link",
  summarize: "lb-summarize",
  open: "lb-open",
} as const

export default defineBackground(() => {
  browser.runtime.onInstalled.addListener(() => {
    void buildMenus()
    void setPanelBehavior()
  })
  browser.runtime.onStartup.addListener(() => {
    void buildMenus()
    void setPanelBehavior()
  })

  // The panel asks for a menu refresh after it has loaded the notebooks (a new notebook in the app shows up here).
  browser.runtime.onMessage.addListener((message: { type?: string }) => {
    if (message?.type === "refreshMenus") void buildMenus()
    return false
  })

  // Gecko: the icon opens the popup (the manifest says so). Chromium: the side panel (setPanelBehavior below).
  browser.contextMenus.onClicked.addListener((info, tab) => {
    void onMenu(info, tab)
  })
})

async function setPanelBehavior() {
  const sp = (browser as unknown as { sidePanel?: { setPanelBehavior(o: { openPanelOnActionClick: boolean }): Promise<void> } }).sidePanel
  if (sp) await sp.setPanelBehavior({ openPanelOnActionClick: true }).catch(() => {})
}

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
  browser.contextMenus.create({ id: MENU.summarize, parentId: MENU.page, title: "Summarize this page…", contexts: ["page"] })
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
  if (id === MENU.open) return openPanel(tab)
  if (id === MENU.summarize) {
    await browser.storage.session.set({ pendingAction: { action: "summarize", tabId: tab?.id, at: Date.now() } })
    return openPanel(tab)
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

async function openPanel(tab?: Browser.tabs.Tab) {
  const b = browser as unknown as {
    sidePanel?: { open(o: { tabId?: number; windowId?: number }): Promise<void> }
    sidebarAction?: { open(): Promise<void> }
  }
  try {
    if (b.sidePanel && tab?.windowId !== undefined) await b.sidePanel.open({ windowId: tab.windowId })
    else if (b.sidebarAction) await b.sidebarAction.open()
    else await browser.action.openPopup()
  } catch {
    // Not from a user gesture, or the browser has neither: the icon still opens it.
  }
}

function notify(message: string) {
  browser.notifications
    .create("localbook", { type: "basic", iconUrl: browser.runtime.getURL("/icon/128.png"), title: "LocalBook", message: message.length > 160 ? message.slice(0, 157) + "…" : message })
    .catch(() => {})
}
