// Long calls (summarize, ask) run in the background, not in the popup: a popup dies the moment it loses focus, and
// with it any fetch it started. The background does the call and writes the job into session storage; every
// surface (popup, side panel, sidebar) shows the same jobs and sees them finish, whether or not it stayed open.

import type { Answer, Summary } from "./api"

export type JobKind = "summarize" | "ask"

export interface SummarizeRequest {
  kind: "summarize"
  tabId: number
  url: string
  title: string
}

export interface AskRequest {
  kind: "ask"
  question: string
  about: "notebook" | "page"
  notebook: string
  notebookName: string
  tabId?: number
  url?: string
  title?: string
}

export type JobRequest = SummarizeRequest | AskRequest

export interface Job {
  id: string
  request: JobRequest
  /** What the job belongs to: the page address for a summary or a page question, the notebook id for a notebook question. */
  scope: string
  status: "running" | "done" | "error"
  startedAt: number
  finishedAt?: number
  summary?: Summary
  answer?: Answer
  error?: string
}

const KEY = "jobs"
const KEEP = 40

export function scopeOf(r: JobRequest): string {
  if (r.kind === "summarize") return `page:${r.url}`
  return r.about === "page" ? `page:${r.url}` : `notebook:${r.notebook}`
}

export async function readJobs(): Promise<Job[]> {
  const r = await browser.storage.session.get(KEY)
  return ((r[KEY] as Job[] | undefined) ?? []).slice().sort((a, b) => a.startedAt - b.startedAt)
}

// Read-modify-write on one storage key: two jobs finishing together must not overwrite each other's row, so every
// write in this context queues behind the previous one.
let chain: Promise<unknown> = Promise.resolve()
function serialized<T>(fn: () => Promise<T>): Promise<T> {
  const next = chain.then(fn, fn)
  chain = next.catch(() => {})
  return next
}

export function writeJob(job: Job): Promise<void> {
  return serialized(async () => {
    const all = await readJobs()
    const i = all.findIndex((j) => j.id === job.id)
    if (i >= 0) all[i] = job
    else all.push(job)
    // Oldest dropped first, so a finished answer is not lost before the person has read it.
    const trimmed = all.sort((a, b) => a.startedAt - b.startedAt).slice(-KEEP)
    await browser.storage.session.set({ [KEY]: trimmed })
  })
}

export function clearJobs(scope?: string, kind?: JobKind): Promise<void> {
  return serialized(async () => {
    const all = await readJobs()
    const kept = all.filter((j) => (scope && j.scope !== scope) || (kind && j.request.kind !== kind))
    await browser.storage.session.set({ [KEY]: scope || kind ? kept : [] })
  })
}

/** Calls `fn` with the job list now and after every change, until the returned function is called. */
export function watchJobs(fn: (jobs: Job[]) => void): () => void {
  void readJobs().then(fn)
  const listener = (changes: Record<string, { newValue?: unknown }>, area: string) => {
    if (area === "session" && changes[KEY]) fn(((changes[KEY].newValue as Job[] | undefined) ?? []).slice().sort((a, b) => a.startedAt - b.startedAt))
  }
  browser.storage.onChanged.addListener(listener)
  return () => browser.storage.onChanged.removeListener(listener)
}

/** Asks the background to run a job; resolves with its id as soon as it is queued. */
export async function startJob(request: JobRequest): Promise<string> {
  const reply = (await browser.runtime.sendMessage({ type: "startJob", request })) as { id?: string; error?: string }
  if (!reply?.id) throw new Error(reply?.error || "The extension's background did not answer.")
  return reply.id
}
