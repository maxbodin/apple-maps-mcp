import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

/** Absolute path to the package root (one level above `src/`). */
export const PROJECT_ROOT = resolve(__dirname, "..");

/** Absolute path to the AppleScript directory. */
export const APPLESCRIPT_DIR = resolve(PROJECT_ROOT, "src", "applescript");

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
 * @param opts Optional timeout (ms) and stdin input.
 */
export function run(
  cmd: string,
  args: string[],
  opts: { timeoutMs?: number; input?: string } = {},
): Promise<RunResult> {
  return new Promise((resolvePromise) => {
    const child = spawn(cmd, args, { stdio: ["pipe", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    const timer = opts.timeoutMs
      ? setTimeout(() => {
          try {
            child.kill("SIGKILL");
          } catch {}
        }, opts.timeoutMs)
      : null;
    child.stdout.on("data", (d) => (stdout += d.toString()));
    child.stderr.on("data", (d) => (stderr += d.toString()));
    child.on("close", (code) => {
      if (timer) clearTimeout(timer);
      resolvePromise({ ok: code === 0, stdout, stderr, code });
    });
    if (opts.input !== undefined) {
      child.stdin.write(opts.input);
    }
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
  return run("osascript", [scriptPath, ...args], { timeoutMs });
}
