// How the extension talks to the LocalBook Mac app: loopback HTTP on 127.0.0.1:8000, authenticated with the
// browser key the app issues in Settings › Agents › Browser extension. On Chromium, where the extension ID is pinned
// by the manifest key, the app also hands out a per-launch token to the pinned origin (/auth/bootstrap), so a
// Chromium install works before any key is pasted. Gecko gives each install a random origin, so there the key is
// the only way in.

export const DEFAULT_ADDRESS = "http://127.0.0.1:8000"

export interface Settings {
  address: string
  key: string
  notebook: string
}

export interface Notebook {
  id: string
  name: string
  source_count: number
}

export interface Captured {
  success: boolean
  source_id: string | null
  title: string
  word_count: number
  error: string | null
}

export interface Summary {
  summary: string
  key_points: string[]
  title: string
  url: string
  word_count: number
  reading_time_minutes: number
}

export interface AskSource {
  number: number
  source_id: string
  filename: string
  chunk_index?: number
  text?: string
}

export interface Answer {
  answer: string
  sources: AskSource[]
  about: "notebook" | "page"
  notebook_id?: string
}

export type Problem = "offline" | "unauthorized" | "forbidden" | "busy" | "request" | "server"

export class ApiError extends Error {
  constructor(public problem: Problem, message: string, public status = 0) {
    super(message)
  }
}

const TOKEN_KEY = "appToken"

export async function getSettings(): Promise<Settings> {
  const r = await browser.storage.local.get(["address", "key", "notebook"])
  return {
    address: (r.address as string) || DEFAULT_ADDRESS,
    key: (r.key as string) || "",
    notebook: (r.notebook as string) || "",
  }
}

export async function saveSettings(patch: Partial<Settings>): Promise<void> {
  const clean: Record<string, string> = {}
  if (patch.address !== undefined) clean.address = patch.address.trim().replace(/\/+$/, "") || DEFAULT_ADDRESS
  if (patch.key !== undefined) clean.key = patch.key.trim()
  if (patch.notebook !== undefined) clean.notebook = patch.notebook
  await browser.storage.local.set(clean)
}

/** True on Chromium builds, where /auth/bootstrap can identify this extension by its pinned ID. */
export const isChromium = browser.runtime.getURL("").startsWith("chrome-extension://")

async function bootstrapToken(address: string): Promise<string | null> {
  try {
    // A POST with a body is a "non-simple" request, so the browser sends the Origin header the app checks.
    const r = await fetch(`${address}/auth/bootstrap`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{}",
    })
    if (!r.ok) return null
    const { token } = (await r.json()) as { token?: string }
    if (token) await browser.storage.session.set({ [TOKEN_KEY]: token })
    return token ?? null
  } catch {
    return null
  }
}

async function problemFrom(res: Response): Promise<ApiError> {
  let detail = ""
  try {
    const body = (await res.json()) as { detail?: string; error?: string }
    detail = body.detail || body.error || ""
  } catch {}
  if (res.status === 401) return new ApiError("unauthorized", detail || "LocalBook did not accept the key.", 401)
  if (res.status === 403) return new ApiError("forbidden", detail || "LocalBook refused this call.", 403)
  if (res.status === 503) return new ApiError("busy", detail || "LocalBook's model is busy. Try again in a moment.", 503)
  if (res.status >= 400 && res.status < 500) return new ApiError("request", detail || `LocalBook refused the request (${res.status}).`, res.status)
  return new ApiError("server", detail || `LocalBook answered ${res.status}.`, res.status)
}

/**
 * fetch() against the app with the right credential: the pasted key as a Bearer token, or (Chromium, no key yet)
 * the bootstrapped app token. A 401 on the token path refreshes the token once (the app restarted).
 */
export async function api(path: string, init: RequestInit = {}): Promise<Response> {
  const { address, key } = await getSettings()
  const headers = new Headers(init.headers || {})
  if (init.body && !headers.has("Content-Type")) headers.set("Content-Type", "application/json")

  const send = async (credential: { key?: string; token?: string }) => {
    const h = new Headers(headers)
    if (credential.key) h.set("Authorization", `Bearer ${credential.key}`)
    else if (credential.token) h.set("X-LocalBook-Token", credential.token)
    try {
      return await fetch(`${address}${path}`, { ...init, headers: h })
    } catch {
      throw new ApiError("offline", "LocalBook is not running on this Mac, or is listening on another address.")
    }
  }

  if (key) {
    const res = await send({ key })
    if (!res.ok) throw await problemFrom(res)
    return res
  }

  if (!isChromium) throw new ApiError("unauthorized", "Paste the browser key from LocalBook › Settings › Agents to connect.", 401)

  let token = ((await browser.storage.session.get(TOKEN_KEY))[TOKEN_KEY] as string | undefined) ?? null
  if (!token) token = await bootstrapToken(address)
  if (!token) {
    // The app is up (bootstrap failed rather than the connection) only if /health answers; tell the two apart.
    try {
      await fetch(`${address}/health`)
    } catch {
      throw new ApiError("offline", "LocalBook is not running on this Mac, or is listening on another address.")
    }
    throw new ApiError("unauthorized", "This browser could not be recognised. Paste the browser key from LocalBook › Settings › Agents.", 401)
  }
  let res = await send({ token })
  if (res.status === 401) {
    await browser.storage.session.remove(TOKEN_KEY)
    token = await bootstrapToken(address)
    if (token) res = await send({ token })
  }
  if (!res.ok) throw await problemFrom(res)
  return res
}

// MARK: the routes

export async function status(): Promise<{ status: string; version: string; features?: string[] }> {
  return (await api("/browser/status")).json()
}

export async function notebooks(): Promise<Notebook[]> {
  return (await api("/browser/notebooks")).json()
}

export async function exists(notebook: string, url: string): Promise<{ exists: boolean; source_id?: string; title?: string }> {
  const q = new URLSearchParams({ notebook_id: notebook, url })
  return (await api(`/browser/exists?${q}`)).json()
}

export async function capturePage(input: { url: string; title: string; content: string; notebook: string }): Promise<Captured> {
  const res = await api("/browser/capture", {
    method: "POST",
    body: JSON.stringify({ url: input.url, title: input.title, content: input.content, notebook_id: input.notebook, capture_type: "page" }),
  })
  return res.json()
}

export async function captureSelection(input: { url: string; title: string; text: string; notebook: string }): Promise<Captured> {
  const res = await api("/browser/capture/selection", {
    method: "POST",
    body: JSON.stringify({ url: input.url, title: input.title, selected_text: input.text, notebook_id: input.notebook }),
  })
  return res.json()
}

export async function captureYouTube(input: { url: string; notebook: string }): Promise<Captured> {
  const res = await api("/browser/capture/youtube", {
    method: "POST",
    body: JSON.stringify({ video_url: input.url, notebook_id: input.notebook }),
  })
  return res.json()
}

export async function summarize(input: { url: string; title: string; content: string }): Promise<Summary> {
  const res = await api("/browser/summarize", { method: "POST", body: JSON.stringify(input) })
  return res.json()
}

export async function askNotebook(input: { notebook: string; question: string }): Promise<Answer> {
  const res = await api("/browser/ask", { method: "POST", body: JSON.stringify({ notebook_id: input.notebook, question: input.question }) })
  return res.json()
}

export async function askPage(input: { question: string; url: string; title: string; text: string }): Promise<Answer> {
  const res = await api("/browser/ask", {
    method: "POST",
    body: JSON.stringify({ question: input.question, page_url: input.url, page_title: input.title, page_text: input.text }),
  })
  return res.json()
}

export function isYouTube(url: string): boolean {
  return /(youtube\.com\/(watch|shorts\/|live\/|embed\/|v\/)|youtu\.be\/)/.test(url)
}

/** A page address without the tracking parameters, for duplicate checks and as the stored address. */
export function cleanUrl(url: string): string {
  try {
    const u = new URL(url)
    for (const p of ["utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "fbclid", "gclid", "mc_cid", "mc_eid"]) u.searchParams.delete(p)
    return u.toString()
  } catch {
    return url
  }
}

export function domainOf(url: string): string {
  try {
    return new URL(url).hostname.replace(/^www\./, "")
  } catch {
    return url
  }
}

/** Words the person can read: the app's detail if there is one, in plain language per kind of failure. */
export function describe(e: unknown): { problem: Problem; message: string } {
  if (e instanceof ApiError) return { problem: e.problem, message: e.message }
  return { problem: "server", message: e instanceof Error ? e.message : String(e) }
}
