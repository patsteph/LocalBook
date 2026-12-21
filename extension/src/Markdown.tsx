// Enough Markdown for a summary or an answer: paragraphs, bullet and numbered lists, **bold**, `code`, headings.
// A dependency-free renderer keeps the extension small and means nothing from the model is ever set as HTML.

import { Fragment, type ReactNode } from "react"

const BULLET = /^\s*[-*•]\s+/
const NUMBERED = /^\s*\d+[.)]\s+/
const HEADING = /^(#{1,6})\s+(.*)$/

export function Markdown({ text }: { text: string }) {
  const blocks: ReactNode[] = []
  const lines: string[] = text.replace(/\r\n/g, "\n").split("\n")
  let i = 0
  let key = 0
  const at = (n: number): string => lines[n] ?? ""
  while (i < lines.length) {
    const line = at(i)
    if (!line.trim()) {
      i++
      continue
    }
    const heading = HEADING.exec(line)
    if (heading) {
      blocks.push(<h3 key={key++}>{inline(heading[2] ?? "")}</h3>)
      i++
      continue
    }
    if (BULLET.test(line) || NUMBERED.test(line)) {
      const ordered = NUMBERED.test(line)
      const marker = ordered ? NUMBERED : BULLET
      const items: string[] = []
      while (i < lines.length && marker.test(at(i))) {
        items.push(at(i).replace(marker, ""))
        i++
      }
      const list = items.map((it, n) => <li key={n}>{inline(it)}</li>)
      blocks.push(ordered ? <ol key={key++}>{list}</ol> : <ul key={key++}>{list}</ul>)
      continue
    }
    const para: string[] = []
    while (i < lines.length && at(i).trim() && !BULLET.test(at(i)) && !NUMBERED.test(at(i)) && !HEADING.test(at(i))) {
      para.push(at(i))
      i++
    }
    blocks.push(<p key={key++}>{inline(para.join(" "))}</p>)
  }
  return <div className="md">{blocks}</div>
}

function inline(text: string): ReactNode {
  const parts = text.split(/(\*\*[^*]+\*\*|`[^`]+`)/g)
  return parts.map((p, n) => {
    if (p.startsWith("**") && p.endsWith("**")) return <strong key={n}>{p.slice(2, -2)}</strong>
    if (p.startsWith("`") && p.endsWith("`")) return <code key={n}>{p.slice(1, -1)}</code>
    return <Fragment key={n}>{p}</Fragment>
  })
}
