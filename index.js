#!/usr/bin/env node

import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const __dirname = dirname(fileURLToPath(import.meta.url));
const ocrScript = join(__dirname, "windows-ocr.ps1");

const tools = [
  {
    name: "ocr_image",
    description:
      "Extract text from a local image using the offline Windows OCR engine. Best for screenshots, UI text, documents, receipts, and code/error screenshots.",
    inputSchema: {
      type: "object",
      properties: {
        image_path: {
          type: "string",
          description: "Absolute or working-directory-relative path to a PNG/JPG/JPEG/BMP/TIFF image.",
        },
        language: {
          type: "string",
          description:
            "OCR language tag, for example auto, en-US, zh-Hans-CN. Defaults to auto.",
          default: "auto",
        },
        include_json: {
          type: "boolean",
          description: "Return line and word bounding boxes as JSON in addition to plain text.",
          default: false,
        },
      },
      required: ["image_path"],
      additionalProperties: false,
    },
  },
];

function send(message) {
  process.stdout.write(`${JSON.stringify(message)}\n`);
}

function callOcr(args) {
  return new Promise((resolve, reject) => {
    const ps = spawn("powershell.exe", [
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      ocrScript,
      "-ImagePath",
      args.image_path,
      "-Language",
      args.language || "auto",
    ], {
      windowsHide: true,
      cwd: process.cwd(),
    });

    let stdout = "";
    let stderr = "";
    ps.stdout.setEncoding("utf8");
    ps.stderr.setEncoding("utf8");
    ps.stdout.on("data", (chunk) => {
      stdout += chunk;
    });
    ps.stderr.on("data", (chunk) => {
      stderr += chunk;
    });
    ps.on("error", reject);
    ps.on("close", (code) => {
      if (code !== 0) {
        reject(new Error(stderr || `PowerShell OCR exited with code ${code}`));
        return;
      }

      try {
        resolve(JSON.parse(stdout));
      } catch (error) {
        reject(new Error(`Could not parse OCR output: ${error.message}\n${stdout}`));
      }
    });
  });
}

async function handle(request) {
  const { id, method, params } = request;

  if (method === "initialize") {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        protocolVersion: params?.protocolVersion || "2025-06-18",
        capabilities: { tools: {} },
        serverInfo: { name: "local-ocr-mcp", version: "0.1.0" },
      },
    };
  }

  if (method === "tools/list") {
    return { jsonrpc: "2.0", id, result: { tools } };
  }

  if (method === "tools/call") {
    const name = params?.name;
    const args = params?.arguments || {};

    if (name !== "ocr_image") {
      return {
        jsonrpc: "2.0",
        id,
        error: { code: -32602, message: `Unknown tool: ${name}` },
      };
    }

    const result = await callOcr(args);
    const text = result.text?.trim() || "";
    const payload = args.include_json
      ? `OCR text:\n${text}\n\nOCR JSON:\n${JSON.stringify(result, null, 2)}`
      : text || "(No text recognized.)";

    return {
      jsonrpc: "2.0",
      id,
      result: {
        content: [{ type: "text", text: payload }],
        structuredContent: result,
      },
    };
  }

  if (id === undefined) {
    return null;
  }

  return {
    jsonrpc: "2.0",
    id,
    error: { code: -32601, message: `Method not found: ${method}` },
  };
}

const rl = createInterface({ input: process.stdin });

rl.on("line", async (line) => {
  if (!line.trim()) return;

  let request;
  try {
    request = JSON.parse(line);
  } catch (error) {
    send({
      jsonrpc: "2.0",
      id: null,
      error: { code: -32700, message: `Parse error: ${error.message}` },
    });
    return;
  }

  try {
    const response = await handle(request);
    if (response) send(response);
  } catch (error) {
    send({
      jsonrpc: "2.0",
      id: request.id ?? null,
      error: { code: -32000, message: error.message },
    });
  }
});
