import { useEffect, useState } from "react"
import { DEFAULT_ADDRESS, describe, getSettings, isChromium, saveSettings, status } from "./api"

export function Options() {
  const [address, setAddress] = useState(DEFAULT_ADDRESS)
  const [key, setKey] = useState("")
  const [show, setShow] = useState(false)
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [sites, setSites] = useState<boolean | null>(null)
  const version = browser.runtime.getManifest().version

  useEffect(() => {
    getSettings().then((s) => {
      setAddress(s.address)
      setKey(s.key)
    })
    browser.permissions.contains({ origins: ["<all_urls>"] }).then(setSites)
  }, [])

  async function save() {
    await saveSettings({ address, key })
    await browser.storage.session.remove("appToken")
    setResult(null)
    await test()
  }

  async function test() {
    try {
      const s = await status()
      setResult({ ok: true, text: `Connected to LocalBook ${s.version}.` })
      browser.runtime.sendMessage({ type: "refreshMenus" }).catch(() => {})
    } catch (e) {
      setResult({ ok: false, text: describe(e).message })
    }
  }

  async function allowSites() {
    const granted = await browser.permissions.request({ origins: ["<all_urls>"] })
    setSites(granted)
  }

  return (
    <div className="shell options">
      <header className="head">
        <img src="/icon/32.png" width={20} height={20} alt="" />
        <span className="brand">LocalBook Companion</span>
        <span className="muted small grow right">{version}</span>
      </header>

      <section className="card">
        <h2>Connection</h2>
        <p>
          In LocalBook, open <strong>Settings › Agents › Browser extension</strong> and click <strong>Connect a Browser…</strong>. Paste the key it shows here.
          {isChromium && " In Chrome, Edge, Brave and Arc the app can also recognise this extension without a key; the key makes that certain."}
        </p>
        <label>
          Browser key
          <div className="row">
            <input type={show ? "text" : "password"} value={key} placeholder="lb-…" onChange={(e) => setKey(e.target.value)} spellCheck={false} />
            <button onClick={() => setShow((s) => !s)}>{show ? "Hide" : "Show"}</button>
          </div>
        </label>
        <label>
          LocalBook address
          <input type="text" value={address} onChange={(e) => setAddress(e.target.value)} spellCheck={false} />
          <span className="muted small">Leave this alone unless LocalBook's Settings › Agents shows another address.</span>
        </label>
        <div className="row">
          <button className="primary" onClick={() => void save()}>
            Save and test
          </button>
          <button onClick={() => void test()}>Test connection</button>
        </div>
        {result && <p className={`notice ${result.ok ? "ok" : "error"}`}>{result.text}</p>}
      </section>

      <section className="card">
        <h2>Reading pages</h2>
        <p>To save or summarize a page, the extension reads the page's text in this browser. It sends that text only to LocalBook on this Mac.</p>
        {sites === false ? (
          <div className="row">
            <span className="badge">Site access is off</span>
            <button onClick={() => void allowSites()}>Allow access to sites</button>
          </div>
        ) : (
          <span className="badge ok">Site access is on</span>
        )}
      </section>

      <section className="card">
        <h2>Updates</h2>
        {isChromium ? (
          <p>
            Chrome, Dia, Arc, Edge and Brave run this extension from the folder it was loaded from. To update: pull the repository, run <code>npm run build</code> in
            <code> extension/</code>, then press <strong>Update</strong> on the extensions page (<code>chrome://extensions</code>), which reloads it. A release zip
            works the same way: unzip over the old folder and press Update.
          </p>
        ) : (
          <p>Zen and Firefox update this extension by themselves: LocalBook's repository publishes each signed release, and the browser checks once a day (about:addons › gear › Check for Updates to do it now).</p>
        )}
      </section>

      <section className="card">
        <h2>What it does</h2>
        <ul>
          <li>Right-click a page, a selection or a link: <strong>Save to LocalBook</strong> › a notebook.</li>
          <li>The panel saves the page or a selection, summarizes the page, and asks a notebook or the page on screen.</li>
          <li>Everything runs through LocalBook's own models on this Mac; nothing is sent anywhere else.</li>
        </ul>
      </section>
    </div>
  )
}
