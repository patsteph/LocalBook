import { useCallback, useEffect, useRef, useState } from "react"
import {
  askNotebook,
  askPage,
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
  summarize,
  type Answer,
  type Notebook,
  type Problem,
  type Summary,
} from "./api"
import { currentTab, isWebPage, readTab, type PageText } from "./extract"
import { Markdown } from "./Markdown"

type Surface = "sidepanel" | "popup"
type Connection = { state: "checking" } | { state: "ready"; version: string } | { state: "problem"; problem: Problem; message: string }
type Notice = { kind: "ok" | "error" | "info"; text: string } | null
type Tab = { id?: number; url: string; title: string; windowId?: number }
type Turn = { question: string; answer?: Answer; error?: string; about: "notebook" | "page" }

export function App({ surface }: { surface: Surface }) {
  const [connection, setConnection] = useState<Connection>({ state: "checking" })
  const [notebooks, setNotebooks] = useState<Notebook[]>([])
  const [notebook, setNotebook] = useState("")
  const [tab, setTab] = useState<Tab | null>(null)
  const [saved, setSaved] = useState<{ title: string } | null>(null)
  const [busy, setBusy] = useState<string | null>(null)
  const [notice, setNotice] = useState<Notice>(null)
  const [summary, setSummary] = useState<Summary | null>(null)
  const [turns, setTurns] = useState<Turn[]>([])
  const [question, setQuestion] = useState("")
  const [about, setAbout] = useState<"notebook" | "page">("notebook")
  const [keyDraft, setKeyDraft] = useState("")
  const pageRef = useRef<PageText | null>(null)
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
    pageRef.current = null
    setSummary(null)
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
    return () => {
      browser.tabs.onActivated.removeListener(onActivated)
      browser.tabs.onUpdated.removeListener(onUpdated)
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

  // "Summarize this page…" from the right-click menu lands here once the panel is open and connected.
  useEffect(() => {
    if (connection.state !== "ready" || !tab) return
    browser.storage.session.get("pendingAction").then(async (r) => {
      const pending = r.pendingAction as { action: string; at: number } | undefined
      if (!pending || Date.now() - pending.at > 30_000) return
      await browser.storage.session.remove("pendingAction")
      if (pending.action === "summarize") void doSummarize()
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [connection.state, tab])

  useEffect(() => {
    answersEnd.current?.scrollIntoView({ behavior: "smooth" })
  }, [turns])

  async function page(): Promise<PageText> {
    if (pageRef.current) return pageRef.current
    if (!tab) throw new Error("No page is open.")
    const t = (await currentTab()) ?? undefined
    const text = await readTab(t ?? ({ id: tab.id, url: tab.url, title: tab.title } as Browser.tabs.Tab))
    pageRef.current = text
    return text
  }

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
          content = (await page()).content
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
      pageRef.current = null // the selection changes between clicks
      const p = await page()
      if (!p.selection.trim()) {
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
    if (!tab) return
    setBusy("Reading and summarizing… this runs on your Mac's own model.")
    setNotice(null)
    try {
      const p = await page()
      if (p.content.length < 200) {
        setNotice({ kind: "info", text: "There is not enough text on this page to summarize." })
        return
      }
      setSummary(await summarize({ url: cleanUrl(tab.url), title: p.title || tab.title, content: p.content }))
    } catch (e) {
      fail(e)
    } finally {
      setBusy(null)
    }
  }

  async function doSaveSummary() {
    if (!tab || !notebook || !summary) return
    setBusy("Saving the summary…")
    try {
      const r = await captureSelection({ url: cleanUrl(tab.url), title: `Summary of ${summary.title || tab.title}`, text: summary.summary, notebook })
      setNotice(r.success ? { kind: "ok", text: "Summary saved as a source." } : { kind: "error", text: r.error || "Could not save the summary." })
    } catch (e) {
      fail(e)
    } finally {
      setBusy(null)
    }
  }

  async function doAsk() {
    const q = question.trim()
    if (!q || busy) return
    setQuestion("")
    setNotice(null)
    const turn: Turn = { question: q, about }
    setTurns((t) => [...t, turn])
    setBusy(about === "page" ? "Reading the page and thinking…" : "Searching the notebook and thinking…")
    try {
      let answer: Answer
      if (about === "page") {
        if (!tab) throw new Error("No page is open.")
        const p = await page()
        answer = await askPage({ question: q, url: cleanUrl(tab.url), title: p.title || tab.title, text: p.content })
      } else {
        if (!notebook) throw new Error("Pick a notebook first.")
        answer = await askNotebook({ notebook, question: q })
      }
      setTurns((t) => t.map((x) => (x === turn ? { ...x, answer } : x)))
    } catch (e) {
      const d = describe(e)
      if (d.problem === "offline" || d.problem === "unauthorized") setConnection({ state: "problem", ...d })
      setTurns((t) => t.map((x) => (x === turn ? { ...x, error: d.message } : x)))
    } finally {
      setBusy(null)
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

  return (
    <div className="shell">
      <Header surface={surface}>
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
        <button onClick={() => void doSummarize()} disabled={!webPage || !!busy || video}>
          Summarize
        </button>
      </div>

      {busy && <p className="muted center working">{busy}</p>}
      {notice && <p className={`notice ${notice.kind}`}>{notice.text}</p>}

      {summary && (
        <section className="card">
          <div className="card-head">
            <h2>Summary</h2>
            <span className="muted small">
              {summary.word_count.toLocaleString()} words · {summary.reading_time_minutes} min read
            </span>
          </div>
          <Markdown text={summary.summary} />
          <div className="row">
            <button onClick={() => void doSaveSummary()} disabled={!notebook || !!busy}>
              Save summary to {nbName}
            </button>
            <button className="link" onClick={() => setSummary(null)}>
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
          {turns.map((t, i) => (
            <div key={i} className="turn">
              <div className="q">{t.question}</div>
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
              {t.error && <div className="a error">{t.error}</div>}
              {!t.answer && !t.error && <div className="a muted">…</div>}
            </div>
          ))}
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
          <button className="primary" type="submit" disabled={!question.trim() || !!busy || (about === "notebook" && !notebook)}>
            Ask
          </button>
        </form>
        <p className="muted small">Answers come from {about === "page" ? "the page on screen" : "this notebook"} only, written by the model on your Mac.</p>
      </section>
    </div>
  )
}

function Header({ surface, children }: { surface: Surface; children?: React.ReactNode }) {
  const b = browser as unknown as { sidebarAction?: { open(): Promise<void> } }
  return (
    <header className="head">
      <img src="/icon/32.png" width={20} height={20} alt="" />
      <span className="brand">LocalBook</span>
      <div className="grow">{children}</div>
      {surface === "popup" && b.sidebarAction && (
        <button className="icon" title="Open in the sidebar" onClick={() => void b.sidebarAction!.open().then(() => window.close())}>
          ▭
        </button>
      )}
      <button className="icon" title="Settings" onClick={() => void browser.runtime.openOptionsPage()}>
        ⚙
      </button>
    </header>
  )
}
