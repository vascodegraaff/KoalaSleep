import {
  WorkflowEntrypoint,
  type WorkflowEvent,
  type WorkflowStep,
} from "cloudflare:workers";

interface D1ExportResult {
  atBookmark?: string;
  filename?: string;
  signedURL?: string;
  status?: "complete" | "error";
  error?: string;
}

export class AccountsBackupWorkflow extends WorkflowEntrypoint<Env> {
  async run(event: Readonly<WorkflowEvent<unknown>>, step: WorkflowStep): Promise<string> {
    const accountId = requiredAccountID(
      this.env.CLOUDFLARE_ACCOUNT_ID,
      "CLOUDFLARE_ACCOUNT_ID",
    );
    const databaseId = requiredUUID(this.env.ACCOUNTS_DATABASE_ID, "ACCOUNTS_DATABASE_ID");
    const apiToken = requiredSecret(this.env.D1_REST_API_TOKEN, "D1_REST_API_TOKEN");
    const exportURL =
      `https://api.cloudflare.com/client/v4/accounts/${accountId}/d1/database/${databaseId}/export`;
    const headers = {
      Authorization: `Bearer ${apiToken}`,
      "Content-Type": "application/json",
    };

    // D1's full SQL export is only exposed through this API. The result itself is
    // streamed directly to the bound R2 bucket and never buffered in Worker memory.
    const bookmark = await step.do(
      "start D1 export",
      {
        retries: { limit: 5, delay: "30 seconds", backoff: "exponential" },
        timeout: "2 minutes",
        sensitive: "output",
      },
      async () => {
        const response = await fetch(exportURL, {
          method: "POST",
          headers,
          body: JSON.stringify({ output_format: "polling" }),
        });
        const result = await parseD1ExportResponse(response);
        if (!result.atBookmark) {
          throw new Error("D1 export did not return a bookmark");
        }
        return result.atBookmark;
      },
    );

    return step.do(
      "store D1 export in R2",
      {
        // The Workers Free plan allows 50 external subrequests per Workflow
        // instance. Reserve calls for starting/downloading the export and keep
        // polling within that hard ceiling.
        retries: { limit: 45, delay: "1 minute", backoff: "constant" },
        timeout: "10 minutes",
        sensitive: "output",
      },
      async () => {
        const response = await fetch(exportURL, {
          method: "POST",
          headers,
          body: JSON.stringify({
            output_format: "polling",
            current_bookmark: bookmark,
          }),
        });
        const result = await parseD1ExportResponse(response);
        if (result.status === "error") {
          throw new Error("D1 export failed");
        }
        if (!result.signedURL || !result.filename) {
          throw new Error("D1 export is not ready");
        }

        const dumpResponse = await fetch(result.signedURL);
        if (!dumpResponse.ok || !dumpResponse.body) {
          throw new Error("D1 export download failed");
        }

        const timestamp = event.schedule?.scheduledTime ?? event.timestamp.getTime();
        const date = new Date(timestamp);
        const safeTimestamp = date.toISOString().replace(/[:.]/g, "-");
        const key =
          `d1/koala-accounts/${date.getUTCFullYear()}/`
          + `${String(date.getUTCMonth() + 1).padStart(2, "0")}/`
          + `${String(date.getUTCDate()).padStart(2, "0")}/`
          + `${safeTimestamp}-${safeFilename(result.filename)}`;

        await this.env.ACCOUNTS_BACKUP_BUCKET.put(key, dumpResponse.body, {
          httpMetadata: { contentType: "application/sql" },
          customMetadata: {
            database_id: databaseId,
            bookmark,
            created_at: date.toISOString(),
          },
        });

        console.log(JSON.stringify({
          event: "accounts_database_backup",
          result: "stored",
          object_key: key,
          bookmark,
        }));
        return key;
      },
    );
  }
}

async function parseD1ExportResponse(response: Response): Promise<D1ExportResult> {
  const body = await readJSONLimited(response, 64_000);
  if (!response.ok || !isRecord(body) || body.success !== true || !isRecord(body.result)) {
    const errorCodes = cloudflareErrorCodes(body);
    const suffix = errorCodes.length > 0 ? ` (codes: ${errorCodes.join(",")})` : "";
    throw new Error(`D1 export API returned HTTP ${response.status}${suffix}`);
  }

  const result = body.result;
  const download = isRecord(result.result) ? result.result : result;
  return {
    atBookmark: stringValue(result.at_bookmark),
    filename: stringValue(download.filename),
    signedURL: httpsURLValue(download.signed_url),
    status: result.status === "complete" || result.status === "error"
      ? result.status
      : undefined,
    error: stringValue(result.error),
  };
}

async function readJSONLimited(response: Response, maximumBytes: number): Promise<unknown> {
  const contentLength = Number(response.headers.get("Content-Length") ?? "0");
  if (Number.isFinite(contentLength) && contentLength > maximumBytes) {
    await response.body?.cancel();
    throw new Error("D1 export API response is too large");
  }
  if (!response.body) return null;

  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > maximumBytes) {
        await reader.cancel("Body too large");
        throw new Error("D1 export API response is too large");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const combined = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return JSON.parse(new TextDecoder().decode(combined));
}

function requiredAccountID(value: string, name: string): string {
  const trimmed = value?.trim();
  if (!trimmed || !/^[0-9a-f]{32}$/i.test(trimmed)) {
    throw new Error(`${name} is not configured`);
  }
  return trimmed;
}

function requiredUUID(value: string, name: string): string {
  const trimmed = value?.trim();
  if (!trimmed || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(trimmed)) {
    throw new Error(`${name} is not configured`);
  }
  return trimmed;
}

function requiredSecret(value: string, name: string): string {
  const trimmed = value?.trim();
  if (!trimmed || trimmed.length < 20 || trimmed.includes("REPLACE")) {
    throw new Error(`${name} is not configured`);
  }
  return trimmed;
}

function safeFilename(value: string): string {
  const cleaned = value.replace(/[^A-Za-z0-9._-]/g, "-").slice(-120);
  return cleaned || "koala-accounts.sql";
}

function httpsURLValue(value: unknown): string | undefined {
  const raw = stringValue(value);
  if (!raw) return undefined;
  try {
    const url = new URL(raw);
    return url.protocol === "https:" ? url.toString() : undefined;
  } catch {
    return undefined;
  }
}

function stringValue(value: unknown): string | undefined {
  return typeof value === "string" && value.length > 0 ? value : undefined;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function cloudflareErrorCodes(value: unknown): string[] {
  if (!isRecord(value) || !Array.isArray(value.errors)) return [];
  return value.errors
    .flatMap((error) => isRecord(error) ? [error.code] : [])
    .filter((code): code is string | number => (
      typeof code === "string" || typeof code === "number"
    ))
    .map(String)
    .slice(0, 5);
}
