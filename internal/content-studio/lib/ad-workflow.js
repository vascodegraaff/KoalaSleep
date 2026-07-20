import { WorkflowEntrypoint } from "cloudflare:workers";
import { runJob } from "./pipeline";

export class AdGenerationWorkflow extends WorkflowEntrypoint {
  async run(event, step) {
    const jobId = String(event.payload?.jobId || "");
    if (!jobId) throw new Error("Generation workflow requires jobId.");

    return step.do("generate-ad", { retries: { limit: 0, delay: "1 second", backoff: "constant" } }, async () => {
      await runJob(jobId, this.env);
      return { jobId, completed: true };
    });
  }
}
