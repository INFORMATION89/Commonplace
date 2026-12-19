import UniformTypeIdentifiers
import WebKit

/// Serves the library's pictures to the page, and nothing else: an address is
/// accepted only if `AttachmentAddress` says it names a file in the attachments folder.
@MainActor final class AttachmentScheme: NSObject, WKURLSchemeHandler {
  private let store: any NoteStoring
  init(store: any NoteStoring) { self.store = store }

  func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
    guard let url = task.request.url, let path = AttachmentAddress.path(for: url), let data = try? store.readAttachment(path) else {
      return task.didFailWithError(URLError(.fileDoesNotExist))
    }
    let headers = ["Content-Type": AttachmentAddress.mimeType(for: path), "Content-Length": String(data.count)]
    guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
      return task.didFailWithError(URLError(.badServerResponse))
    }
    task.didReceive(response)
    task.didReceive(data)
    task.didFinish()
  }
  func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
