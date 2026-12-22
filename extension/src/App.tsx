import { useCallback, useEffect, useRef, useState } from "react"
import {
  capturePage,
  captureSelection,
  captureYouTube,
  cleanUrl,
  describe,
  domainOf,
  exists,
  getSettings,
  isYouTube,
  notebooks as fetchNotebooks,
  saveSettings,
  status as fetchStatus,
  type Notebook,
  type Problem,
} from "./api"
import { currentTab, isWebPage, readTab } from "./extract"
import { clearJobs, startJob, watchJobs, type Job } from "./jobs"
import { Markdown } from "./Markdown"

// One panel for every surface and every browser: the toolbar popup (Chrome, Dia, Arc, Edge, Brave, Zen, Firefox),
// Chromium's side panel, Gecko's sidebar. Long work (summarize, ask) runs in the background and shows up here
// from session storage, so a popup can close and the answer is still there when it opens again.

type Surface = "sidepanel" | "popup"
type Connection = { state: "checking" } | { state: "ready"; version: string } | { state: "problem"; problem: Problem; message: string }
type Notice = { kind: "ok" | "error" | "info"; text: string } | null
type Tab = { id?: number; url: string; title: string; windowId?: number }

export function App({ surface }: { surface: Surface }) {
  const [connection, setConnection] = useState<Connection>({ state: "checking" })
  const [notebooks, setNotebooks] = useState<Notebook[]>([])
  const [notebook, setNotebook] = useState("")
  const [tab, setTab] = useState<Tab | null>(null)
  const [saved, setSaved] = useState<{ title: string } | null>(null)
  const [busy, setBusy] = useState<string | null>(null)
  const [notice, setNotice] = useState<Notice>(null)
  const [jobs, setJobs] = useState<Job[]>([])
  const [question, setQuestion] = useState("")
  const [about, setAbout] = useState<"notebook" | "page">("notebook")
  const [keyDraft, setKeyDraft] = useState("")
  const answersEnd = useRef<HTMLDivElement>(null)

  const connect = useCallback(async () => {
    setConnection({ state: "checking" })
    try {
      const s = await fetchStatus()
      const list = await fetchNotebooks()
      setNotebooks(list)
      const settings = await getSettings()
      const chosen = list.some((n) => n.id === settings.notebook) ? settings.notebook : list[0]?.id || ""
      setNotebook(chosen)
      if (chosen !== settings.notebook) await saveSettings({ notebook: chosen })
      setConnection({ state: "ready", version: s.version })
      browser.runtime.sendMessage({ type: "refreshMenus" }).catch(() => {})
    } catch (e) {
      const d = describe(e)
      setConnection({ state: "problem", ...d })
    }
  }, [])

  const loadTab = useCallback(async () => {
    const t = await currentTab()
    if (!t || !t.url) {
      setTab(null)
      return
    }
    setTab({ id: t.id, url: t.url, title: t.title || t.url, windowId: t.windowId })
    setSaved(null)
  }, [])

  useEffect(() => {
    void connect()
    void loadTab()
    const onActivated = () => void loadTab()
    const onUpdated = (_id: number, change: { status?: string }, t: Browser.tabs.Tab) => {
      if (change.status === "complete" && t.active) void loadTab()
    }
    browser.tabs.onActivated.addListener(onActivated)
    browser.tabs.onUpdated.addListener(onUpdated)
    const stop = watchJobs(setJobs)
    return () => {
      browser.tabs.onActivated.removeListener(onActivated)
      browser.tabs.onUpdated.removeListener(onUpdated)
      stop()
    }
  }, [connect, loadTab])

  // Is this page already in the chosen notebook?
  useEffect(() => {
    if (connection.state !== "ready" || !tab || !notebook || !isWebPage(tab.url)) return
    let cancelled = false
    exists(notebook, cleanUrl(tab.url))
      .then((r) => {
        if (!cancelled) setSaved(r.exists ? { title: r.title || tab.title } : null)
      })
      .catch(() => {})
    return () => {
      cancelled = true
    }
  }, [connection.state, tab, notebook])

  const pageScope = tab ? `page:${tab.url}` : ""
  const askScope = about === "page" ? pageScope : `notebook:${notebook}`
  const summaryJob = [...jobs].reverse().find((j) => j.request.kind === "summarize" && j.scope === pageScope)
  const turns = jobs.filter((j) => j.request.kind === "ask" && j.scope === askScope)
  const running = jobs.some((j) => j.status === "running" && (j.scope === pageScope || j.scope === askScope))

  useEffect(() => {
    answersEnd.current?.scrollIntoView({ behavior: "smooth" })
  }, [turns.length, running])

  function fail(e: unknown) {
    const d = describe(e)
    if (d.problem === "offline" || d.problem === "unauthorized") setConnection({ state: "problem", ...d })
    else setNotice({ kind: "error", text: d.message })
  }

  async function chooseNotebook(id: string) {
    setNotebook(id)
    await saveSettings({ notebook: id })
  }

  async function doSavePage() {
    if (!tab || !notebook) return
    setBusy("Saving the page…")
    setNotice(null)
    try {
      let r
      if (isYouTube(tab.url)) r = await captureYouTube({ url: tab.url, notebook })
      else {
        let content = ""
        try {
          const t = await currentTab()
          if (t) content = (await readTab(t)).content
        } catch {
          // The app loads the address itself when the page cannot be read here.
        }
        r = await capturePage({ url: cleanUrl(tab.url), title: tab.title, content, notebook })
      }
      if (r.success) {
        setSaved({ title: r.title || tab.title })
        setNotice({ kind: "ok", text: r.word_count ? `Saved. ${r.word_count.toLocaleString()} words are being indexed.` : "Saved to the notebook." })
      } else setNotice({ kind: "error", text: r.error || "LocalBook could not save the page." })
    } catch (e) {
      fail(e)
    } finally {
      setBusy(null)
    }
  }

  async function doSaveSelection() {
    if (!tab || !notebook) return
    setBusy("Saving the selection…")
    setNotice(null)
    try {
      const t = await currentTab()
      const p = t ? await readTab(t) : null
      if (!p?.selection.trim()) {
        setNotice({ kind: "info", text: "Select some text on the page first." })
        return
      }
      const r = await captureSelection({ url: cleanUrl(tab.url), title: tab.title, text: p.selection, notebook })
      setNotice(r.success ? { kind: "ok", text: "Selection saved as its own source." } : { kind: "error", text: r.error || "LocalBook could not save the selection." })
    } catch (e) {
      fail(e)
    } finally {
      setBusy(null)
    }
  }

  async function doSummarize() {
    if (!tab?.id) return
    setNotice(null)
    try {
      await startJob({ kind: "summarize", tabId: tab.id, url: tab.url, title: tab.title })
    } catch (e) {
      fail(e)
    }
  }

  async function doSaveSummary() {
    if (!tab || !notebook || !summaryJob?.summary) return
    setBusy("Saving the summary…")
    try {
      const s = summaryJob.summary
      const r = await captureSelection({ url: cleanUrl(tab.url), title: `Summary of ${s.title || tab.title}`, text: s.summary, notebook })
      setNotice(r.success ? { kind: "ok", text: "Summary saved as a source." } : { kind: "error", text: r.error || "Could not save the summary." })
    } catch (e) {
      fail(e)
    } finally {
      setBusy(null)
    }
  }

  async function doAsk() {
    const q = question.trim()
    if (!q || running) return
    setQuestion("")
    setNotice(null)
    try {
      const nbName = notebooks.find((n) => n.id === notebook)?.name || ""
      if (about === "page") {
        if (!tab?.id) throw new Error("No page is open.")
        await startJob({ kind: "ask", question: q, about, notebook, notebookName: nbName, tabId: tab.id, url: tab.url, title: tab.title })
      } else {
        if (!notebook) throw new Error("Pick a notebook first.")
        await startJob({ kind: "ask", question: q, about, notebook, notebookName: nbName })
      }
    } catch (e) {
      fail(e)
    }
  }

  async function pasteKey() {
    if (!keyDraft.trim()) return
    await saveSettings({ key: keyDraft })
    setKeyDraft("")
    await connect()
  }

  const nbName = notebooks.find((n) => n.id === notebook)?.name || "a notebook"

  // MARK: states

  if (connection.state === "checking") {
    return (
      <div className="shell">
        <Header surface={surface} />
        <p className="muted center">Connecting to LocalBook…</p>
      </div>
    )
  }

  if (connection.state === "problem") {
    const p = connection
    return (
      <div className="shell">
        <Header surface={surface} />
        <div className="card">
          {p.problem === "offline" ? (
            <>
              <h2>LocalBook is not running</h2>
              <p>Open LocalBook on this Mac, then try again. The extension talks only to the app on this machine; nothing goes anywhere else.</p>
              <p className="muted">If the app is open, check Settings › Agents: the local API should say "Listening".</p>
            </>
          ) : (
            <>
              <h2>Connect this browser</h2>
              <p>In LocalBook, open <strong>Settings › Agents › Browser extension</strong>, click <strong>Connect a Browser…</strong> and paste the key here.</p>
              <div className="row">
                <input type="password" placeholder="lb-…" value={keyDraft} onChange={(e) => setKeyDraft(e.target.value)} onKeyDown={(e) => e.key === "Enter" && void pasteKey()} autoFocus />
                <button className="primary" onClick={() => void pasteKey()} disabled={!keyDraft.trim()}>
                  Connect
                </button>
              </div>
              {p.message && <p className="muted small">{p.message}</p>}
            </>
          )}
          <div className="row">
            <button onClick={() => void connect()}>Try again</button>
            <button className="link" onClick={() => void browser.runtime.openOptionsPage()}>
              Settings
            </button>
          </div>
        </div>
      </div>
    )
  }

  const webPage = !!tab && isWebPage(tab.url)
  const video = !!tab && isYouTube(tab.url)
  const summarizing = summaryJob?.status === "running"

  return (
    <div className="shell">
      <Header surface={surface} windowId={tab?.windowId}>
        <select value={notebook} onChange={(e) => void chooseNotebook(e.target.value)} title="Notebook" disabled={notebooks.length === 0}>
          {notebooks.length === 0 && <option value="">No notebooks yet</option>}
          {notebooks.map((n) => (
            <option key={n.id} value={n.id}>
              {n.name}
            </option>
          ))}
        </select>
      </Header>

      {tab && (
        <div className="page">
          <div className="page-title" title={tab.url}>
            {tab.title}
          </div>
          <div className="page-meta">
            <span>{domainOf(tab.url)}</span>
            {saved ? <span className="badge ok">In {nbName}</span> : webPage ? <span className="badge">Not saved</span> : null}
          </div>
        </div>
      )}

      <div className="actions">
        <button className="primary" onClick={() => void doSavePage()} disabled={!webPage || !notebook || !!busy}>
          {video ? "Save video" : saved ? "Save again" : "Save page"}
        </button>
        <button onClick={() => void doSaveSelection()} disabled={!webPage || !notebook || !!busy || video}>
          Save selection
        </button>
        <button onClick={() => void doSummarize()} disabled={!webPage || summarizing || video}>
          {summarizing ? "Summarizing…" : "Summarize"}
        </button>
      </div>

      {busy && <p className="muted center working">{busy}</p>}
      {summarizing && <p className="muted center working">Reading and summarizing on your Mac's own model… you can close this; the summary will be here.</p>}
      {notice && <p className={`notice ${notice.kind}`}>{notice.text}</p>}
      {summaryJob?.status === "error" && <p className="notice error">{summaryJob.error}</p>}

      {summaryJob?.summary && (
        <section className="card">
          <div className="card-head">
            <h2>Summary</h2>
            <span className="muted small">
              {summaryJob.summary.word_count.toLocaleString()} words · {summaryJob.summary.reading_time_minutes} min read
            </span>
          </div>
          <Markdown text={summaryJob.summary.summary} />
          <div className="row">
            <button onClick={() => void doSaveSummary()} disabled={!notebook || !!busy}>
              Save summary to {nbName}
            </button>
            <button className="link" onClick={() => void clearJobs(pageScope, "summarize")}>
              Clear
            </button>
          </div>
        </section>
      )}

      <section className="ask">
        <div className="ask-head">
          <h2>Ask</h2>
          <div className="segment">
            <button className={about === "notebook" ? "on" : ""} onClick={() => setAbout("notebook")} disabled={!notebook}>
              {nbName}
            </button>
            <button className={about === "page" ? "on" : ""} onClick={() => setAbout("page")} disabled={!webPage || video}>
              This page
            </button>
          </div>
        </div>
        <div className="turns">
          {turns.map((t) => (
            <div key={t.id} className="turn">
              <div className="q">{t.request.kind === "ask" ? t.request.question : ""}</div>
              {t.answer && (
                <div className="a">
                  <Markdown text={t.answer.answer || "The notebook has nothing on that."} />
                  {t.answer.sources?.length > 0 && (
                    <ol className="sources">
                      {t.answer.sources.map((s) => (
                        <li key={`${s.number}-${s.source_id}`} title={s.text || ""}>
                          {s.filename}
                        </li>
                      ))}
                    </ol>
                  )}
                </div>
              )}
              {t.status === "error" && <div className="a error">{t.error}</div>}
              {t.status === "running" && <div className="a muted working">Thinking… you can close this; the answer will be here.</div>}
            </div>
          ))}
          {turns.length > 0 && (
            <button className="link small" onClick={() => void clearJobs(askScope, "ask")}>
              Clear this conversation
            </button>
          )}
          <div ref={answersEnd} />
        </div>
        <form
          className="composer"
          onSubmit={(e) => {
            e.preventDefault()
            void doAsk()
          }}
        >
          <textarea
            rows={2}
            placeholder={about === "page" ? "Ask about this page…" : `Ask ${nbName}…`}
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter" && !e.shiftKey) {
                e.preventDefault()
                void doAsk()
              }
            }}
          />
          <button className="primary" type="submit" disabled={!question.trim() || running || (about === "notebook" && !notebook)}>
            Ask
          </button>
        </form>
        <p className="muted small">Answers come from {about === "page" ? "the page on screen" : "this notebook"} only, written by the model on your Mac.</p>
      </section>
    </div>
  )
}

/** The persistent panel exists in every browser: Chromium's side panel, Gecko's sidebar. The popup offers it. */
function hasPanel(): boolean {
  const b = browser as unknown as { sidePanel?: unknown; sidebarAction?: unknown }
  return !!(b.sidePanel || b.sidebarAction)
}

function Header({ surface, windowId, children }: { surface: Surface; windowId?: number; children?: React.ReactNode }) {
  async function pin() {
    const b = browser as unknown as {
      sidePanel?: { open(o: { windowId: number }): Promise<void> }
      sidebarAction?: { open(): Promise<void> }
    }
    try {
      // From a popup this is a user gesture on both engines; it has to happen here, not in the background.
      if (b.sidePanel) {
        const id = windowId ?? (await browser.windows.getCurrent()).id
        if (id !== undefined) await b.sidePanel.open({ windowId: id })
      } else if (b.sidebarAction) await b.sidebarAction.open()
      window.close()
    } catch {
      await browser.runtime.sendMessage({ type: "openPanel", windowId }).catch(() => {})
    }
  }
  return (
    <header className="head">
      <img src="/icon/32.png" width={20} height={20} alt="" />
      <span className="brand">LocalBook</span>
      <div className="grow">{children}</div>
      {surface === "popup" && hasPanel() && (
        <button className="icon" title="Keep open at the side" onClick={() => void pin()}>
          ▭
        </button>
      )}
      <button className="icon" title="Settings" onClick={() => void browser.runtime.openOptionsPage()}>
        ⚙
      </button>
    </header>
  )
}
