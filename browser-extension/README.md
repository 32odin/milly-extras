# Milly Capture browser extension

A small Manifest V3 extension for Chrome, Edge and compatible browsers. It
opens a popup with the current page and selected text, then hands them to
Milly through the `milly://` URL scheme:

```text
milly://capture?url=<page URL>&title=<page title>&text=<selected text>
```

Milly saves the capture as a regular Markdown note in `<vault>/Inbox/` with
`title`, `source` and `created` frontmatter, then opens it. Duplicate names get
a numeric suffix (`Note 2.md`, `Note 3.md`, ...).

## Install

1. Open `chrome://extensions` (or `edge://extensions`).
2. Enable **Developer mode**.
3. Choose **Load unpacked** and select this `browser-extension/` folder.

## URL handler

The desktop app registers `milly://` for the current user on Windows and ships
the handler declaration in its macOS/Linux packages. For portable builds or
manual setups, point the scheme at the Milly executable, for example on
Windows:

```powershell
New-Item -Path "HKCU:\Software\Classes\milly" -Force | Out-Null
Set-ItemProperty "HKCU:\Software\Classes\milly" "(default)" "URL:Milly Capture Protocol"
New-ItemProperty "HKCU:\Software\Classes\milly" -Name "URL Protocol" -Value "" | Out-Null
New-Item -Path "HKCU:\Software\Classes\milly\shell\open\command" -Force | Out-Null
Set-ItemProperty "HKCU:\Software\Classes\milly\shell\open\command" "(default)" '"C:\Path\To\milly.exe" "%1"'
```

With Milly already running, a capture link is forwarded to the running window
for the matching vault and saved into its `Inbox/`; with Milly closed, the
launched process saves the capture and opens the new note.

## Notes

- Query values are URL-encoded by `URLSearchParams`; `text` may contain
  newlines and Cyrillic text.
- Only the `capture` host is handled; other `milly://` links are rejected.
- The extension asks only for `activeTab` and `scripting`, and only reads the
  current tab when the popup is opened.
