import { env } from "cloudflare:workers";
import { describe, expect, it } from "vitest";

import {
  leaderboardTesting,
  type BadgeID,
  type LeaderboardSnapshot,
  type LeaderboardXPEvent,
} from "../src/leaderboard.ts";
import type { LeagueRoom } from "../src/league-room.ts";

const weekID = "2026-07-20";

function room(name = crypto.randomUUID()) {
  return env.LEAGUE_ROOMS.getByName(`${weekID}:seedling:${name}`) as DurableObjectStub<LeagueRoom>;
}

function event(
  id: string,
  rewardKind: LeaderboardXPEvent["reward_kind"],
  dayID = weekID,
): LeaderboardXPEvent {
  return {
    source_event_id: id,
    day_id: dayID,
    reward_kind: rewardKind,
  };
}

describe("LeagueRoom", () => {
  it("ranks members from server-calculated, idempotent XP", async () => {
    const stub = room();
    const mara = await stub.join(
      "11111111-1111-4111-8111-111111111111",
      "Mara",
      weekID,
      "seedling",
      ["first-night", "week-streak"],
    );
    const jun = await stub.join(
      "22222222-2222-4222-8222-222222222222",
      "Jun",
      weekID,
      "seedling",
      ["first-night"],
    );

    await stub.submitEvents(
      "11111111-1111-4111-8111-111111111111",
      [
        event("mara:wake", "wakeMission"),
        event("mara:check-in", "morningCheckIn"),
        event("mara:wake", "wakeMission"),
      ],
    );
    const result = await stub.submitEvents(
      "22222222-2222-4222-8222-222222222222",
      [event("jun:quest", "quest")],
    );

    expect(result.snapshot.members.map((member) => member.display_name)).toEqual([
      "Mara",
      "Jun",
    ]);
    expect(result.snapshot.members.map((member) => member.xp)).toEqual([40, 10]);
    expect(result.snapshot.members.map((member) => member.rank)).toEqual([1, 2]);
    expect(result.snapshot.members[0]?.badge_ids).toEqual([
      "first-night",
      "week-streak",
    ]);
    expect(result.snapshot.members[1]?.badge_ids).toEqual(["first-night"]);
    expect(mara.viewerMemberId).not.toBe(jun.viewerMemberId);
    expect(result.snapshot.members.some((member) => (
      member.id === "11111111-1111-4111-8111-111111111111"
    ))).toBe(false);
  });

  it("updates a member badge case without clearing it during live rejoins", async () => {
    const stub = room();
    const userID = "66666666-6666-4666-8666-666666666666";

    await stub.join(
      userID,
      "Nia",
      weekID,
      "seedling",
      ["first-night", "first-spark"],
    );
    await stub.join(userID, "Nia", weekID, "seedling");
    expect((await stub.snapshot()).members[0]?.badge_ids).toEqual([
      "first-night",
      "first-spark",
    ]);

    await stub.join(
      userID,
      "Nia",
      weekID,
      "seedling",
      ["week-streak"],
    );
    expect((await stub.snapshot()).members[0]?.badge_ids).toEqual([
      "week-streak",
    ]);
  });

  it("caps one member at 80 XP per day", async () => {
    const stub = room();
    const userID = "33333333-3333-4333-8333-333333333333";
    await stub.join(userID, "Pip", weekID, "seedling");

    const result = await stub.submitEvents(userID, [
      event("pip:wake:1", "wakeMission"),
      event("pip:wake:2", "wakeMission"),
      event("pip:bonus", "completeNightBonus"),
      event("pip:quest", "quest"),
    ]);

    expect(result.snapshot.members[0]?.xp).toBe(80);
  });

  it("streams a viewer-specific snapshot over WebSocket", async () => {
    const stub = room();
    const joined = await stub.join(
      "44444444-4444-4444-8444-444444444444",
      "Sana",
      weekID,
      "seedling",
    );
    const response = await stub.fetch(new Request("https://room.test/live", {
      headers: {
        Upgrade: "websocket",
        "X-Koala-Viewer-Member-ID": joined.viewerMemberId,
      },
    }));
    const socket = response.webSocket;

    expect(response.status).toBe(101);
    expect(socket).not.toBeNull();
    socket?.accept();
    const snapshot = await new Promise<LeaderboardSnapshot>((resolve, reject) => {
      const timeout = setTimeout(
        () => reject(new Error("Timed out waiting for the live snapshot")),
        1_000,
      );
      socket?.addEventListener("message", (message) => {
        clearTimeout(timeout);
        resolve(JSON.parse(String(message.data)) as LeaderboardSnapshot);
      }, { once: true });
    });

    expect(snapshot.viewer_member_id).toBe(joined.viewerMemberId);
    expect(snapshot.members[0]?.online).toBe(true);
    socket?.close(1000, "test complete");
  });

  it("removes public profile and XP together", async () => {
    const stub = room();
    const userID = "55555555-5555-4555-8555-555555555555";
    await stub.join(userID, "Theo", weekID, "seedling");
    await stub.submitEvents(userID, [event("theo:quest", "quest")]);

    await stub.removeMember(userID);

    expect((await stub.snapshot()).members).toEqual([]);
  });
});

describe("leaderboard badge request validation", () => {
  it("deduplicates recognized badge IDs", () => {
    const parsed = leaderboardTesting.parseJoinRequest(JSON.stringify({
      tier: "seedling",
      badge_ids: ["first-night", "first-night", "quiet-night"] satisfies BadgeID[],
    }));

    expect(parsed.badgeIDs).toEqual(["first-night", "quiet-night"]);
  });

  it("rejects badge IDs that do not map to app artwork", () => {
    expect(() => leaderboardTesting.parseJoinRequest(JSON.stringify({
      tier: "seedling",
      badge_ids: ["made-up-badge"],
    }))).toThrow("Badge IDs must be recognized");
  });
});
