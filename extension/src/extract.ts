// Reading the page: the content script answers when it is there; otherwise the same function is injected with
// scripting.executeScript (Gecko lets the person revoke site access, and some pages never get a content script).

export interface PageText {
  title: string
  content: string
  selection: string
}

/** Runs INSIDE the page. Self-contained on purpose: executeScript serialises it, so no closures and no imports. */
export function readPage(): PageText {
  const selectors = ["article", "main", '[role="main"]', ".post-content", ".article-body", ".entry-content", "#content"]
  let el: HTMLElement | null = null
  for (const sel of selectors) {
    const found = document.querySelector<HTMLElement>(sel)
    if (found && (found.textContent || "").trim().length > 200) {
      el = found
      break
    }
  }
  el = el || document.body
  const content = el ? (el.innerText || el.textContent || "").trim() : ""
  return { title: document.title, content, selection: window.getSelection()?.toString() || "" }
}

export async function currentTab(): Promise<Browser.tabs.Tab | null> {
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true })
  return tab ?? null
}

export function isWebPage(url: string | undefined): boolean {
  return !!url && /^https?:\/\//.test(url)
}

/** Everything a capture or a question needs from the tab, or a reason it cannot be read. */
export async function readTab(tab: Browser.tabs.Tab): Promise<PageText> {
  if (!tab.id || !isWebPage(tab.url)) throw new Error("This page cannot be read (only web pages can).")
  try {
    const reply = (await browser.tabs.sendMessage(tab.id, { type: "readPage" })) as PageText | undefined
    if (reply && typeof reply.content === "string") return reply
  } catch {
    // no content script here; fall through
  }
  try {
    const results = await browser.scripting.executeScript({ target: { tabId: tab.id }, func: readPage })
    const first = results[0]?.result as PageText | undefined
    if (first) return first
  } catch {
    // site access denied, or a page the browser protects
  }
  const granted = await browser.permissions.contains({ origins: ["<all_urls>"] })
  if (!granted) throw new Error("LocalBook Companion needs access to the sites you visit to read this page. Allow it in the extension's settings.")
  throw new Error("This page cannot be read. The browser protects it, or it is still loading.")
}
