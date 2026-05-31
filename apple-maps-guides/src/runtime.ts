import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const APPLESCRIPT_DIR = resolve(__dirname, "..", "src", "applescript");

/** Result of a child-process invocation. */
export interface RunResult {
  ok: boolean;
  stdout: string;
  stderr: string;
  code: number | null;
}

/**
 * Spawn a child process and capture stdout/stderr.
 * @param cmd Executable to run.
 * @param args Command-line arguments.
 * @param timeoutMs Optional hard timeout in milliseconds (SIGKILL on expiry).
 */
function run(
  cmd: string,
  args: string[],
  timeoutMs?: number,
): Promise<RunResult> {
  return new Promise((resolvePromise) => {
    const child = spawn(cmd, args, { stdio: ["pipe", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    const timer = timeoutMs
      ? setTimeout(() => {
          try {
            child.kill("SIGKILL");
          } catch {}
        }, timeoutMs)
      : null;
    child.stdout.on("data", (d) => (stdout += d.toString()));
    child.stderr.on("data", (d) => (stderr += d.toString()));
    child.on("close", (code) => {
      if (timer) clearTimeout(timer);
      resolvePromise({ ok: code === 0, stdout, stderr, code });
    });
    child.stdin.end();
  });
}

/**
 * Invoke an AppleScript file from `src/applescript/` via `osascript`.
 * @param scriptName File name (e.g. `list_guides.applescript`).
 * @param args Positional arguments forwarded to the script's `on run argv` handler.
 * @param timeoutMs Hard timeout in milliseconds (SIGKILL on expiry).
 */
export async function runAppleScript(
  scriptName: string,
  args: string[] = [],
  timeoutMs = 30_000,
): Promise<RunResult> {
  const scriptPath = resolve(APPLESCRIPT_DIR, scriptName);
  return run("osascript", [scriptPath, ...args], timeoutMs);
}
