import { handleRequest } from "./index.ts";
import { cleanupExpiredLeaderboardMemberships } from "./leaderboard.ts";
export { AccountsBackupWorkflow } from "./backup.ts";
export { LeagueRoom } from "./league-room.ts";

export default {
  fetch(request, env): Promise<Response> {
    return handleRequest(request, env);
  },
  async scheduled(controller, env): Promise<void> {
    await Promise.all([
      env.ACCOUNTS_BACKUP_WORKFLOW.create({
        id: `accounts-backup-${controller.scheduledTime}`,
      }),
      cleanupExpiredLeaderboardMemberships(env),
    ]);
  },
} satisfies ExportedHandler<Env>;
