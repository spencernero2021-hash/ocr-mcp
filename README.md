# local-ocr-mcp

Offline OCR MCP server for Claude Code and other MCP clients on Windows.

It uses the built-in Windows OCR engine through PowerShell, so it does not require API keys, paid quota, Tesseract, Gemini, or any cloud service.

## Requirements

- Windows with OCR language packs installed.
- Node.js 18 or newer.
- PowerShell.

## Tool

- `ocr_image`: extracts text from a local image.
- `ocr_clipboard_image`: extracts text from the current Windows clipboard image.

Arguments:

- `image_path`: local image path.
- `language`: `auto`, `en-US`, or `zh-Hans-CN`.
- `include_json`: include bounding boxes and line details.

For `ocr_clipboard_image`, take a screenshot with `Win+Shift+S`, then call the tool without `image_path`.

## Quick test

```powershell
node .\index.js
```

For a direct OCR test:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows-ocr.ps1 -ImagePath C:\path\to\screenshot.png -Language auto
```

## Claude Code config

Add this to a project `.mcp.json`, replacing the path with your local clone path:

```json
{
  "mcpServers": {
    "local-ocr": {
      "command": "node",
      "args": ["C:\\path\\to\\ocr-mcp\\index.js"]
    }
  }
}
```

Then restart Claude Code and approve the MCP server if prompted.
