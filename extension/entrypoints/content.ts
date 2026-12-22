import { readPage } from "@/src/extract"

// Answers the panel's "read this page": the article element's text and the current selection. Nothing runs until asked.
export default defineContentScript({
  matches: ["<all_urls>"],
  runAt: "document_idle",
  main() {
    browser.runtime.onMessage.addListener((message: { type?: string }, _sender, sendResponse) => {
      if (message?.type === "readPage") {
        sendResponse(readPage())
        return true
      }
      return false
    })
  },
})
