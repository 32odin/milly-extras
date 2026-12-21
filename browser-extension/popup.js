const summary = document.getElementById("summary");
const status = document.getElementById("status");
const save = document.getElementById("save");

let page = { url: "", title: "", text: "" };

function captureUri(page) {
  const params = new URLSearchParams();
  if (page.url) params.set("url", page.url);
  if (page.title) params.set("title", page.title);
  if (page.text) params.set("text", page.text);
  return "milly://capture?" + params.toString();
}

async function readPage() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  let text = "";
  if (tab && tab.id) {
    try {
      const [result] = await chrome.scripting.executeScript({
        target: { tabId: tab.id },
        func: () => String(window.getSelection ? window.getSelection() : ""),
      });
      text = String((result && result.result) || "").trim();
    } catch (_) {
      // Restricted pages (browser UI, PDF viewers) cannot be scripted; the
      // URL and title are still enough for a capture.
    }
  }
  page = {
    url: (tab && tab.url) || "",
    title: (tab && tab.title) || "",
    text,
  };
  summary.textContent = page.title || page.url || "Nothing to capture on this tab.";
}

save.addEventListener("click", () => {
  if (!page.url && !page.title && !page.text) {
    status.textContent = "Nothing to capture.";
    return;
  }
  status.textContent = "Opening Milly...";
  window.location.href = captureUri(page);
});

readPage().catch((error) => {
  summary.textContent = "Current tab is unavailable.";
  status.textContent = String(error);
});
