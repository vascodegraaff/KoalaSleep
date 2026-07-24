import { cloudflarePool } from "@cloudflare/vitest-pool-workers";
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    include: ["test/**/*.do.test.ts"],
    pool: cloudflarePool({
      main: "./src/worker.ts",
      wrangler: {
        configPath: "./wrangler.jsonc",
      },
    }),
  },
});
