import "server-only";

let tail: Promise<void> = Promise.resolve();

function serializeEnabled(env: Record<string, string | undefined> = process.env): boolean {
  const raw = env.WORKER_SERIALIZE_SANDBOX?.trim().toLowerCase();
  return raw !== "false" && raw !== "0";
}

/**
 * Serializes heavy runsc sandbox containers (YARA-X scan and v1 Forge/NeoForge execution)
 * within a Worker process so their peak memory budgets never stack on 8 GB hosts.
 * Set WORKER_SERIALIZE_SANDBOX=false on larger multi-slot hosts to allow overlap.
 */
export async function withSandboxMutex<T>(work: () => Promise<T>, signal?: AbortSignal): Promise<T> {
  if (!serializeEnabled()) return work();
  signal?.throwIfAborted();
  let release!: () => void;
  const gate = new Promise<void>(resolve => { release = resolve; });
  const prior = tail;
  tail = prior.then(() => gate);
  try {
    await new Promise<void>((resolve, reject) => {
      if (signal?.aborted) { reject(signal.reason); return; }
      const onAbort = () => reject(signal!.reason);
      signal?.addEventListener("abort", onAbort, { once: true });
      prior.then(() => {
        signal?.removeEventListener("abort", onAbort);
        resolve();
      });
    });
    signal?.throwIfAborted();
    return await work();
  } finally {
    release();
  }
}
