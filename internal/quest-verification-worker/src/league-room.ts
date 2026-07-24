import { DurableObject } from "cloudflare:workers";

import {
  LeagueRoomCore,
  type BadgeID,
  type LeaderboardSnapshot,
  type LeaderboardXPEvent,
  type LeagueTier,
  type RoomJoinResult,
} from "./leaderboard.ts";

export class LeagueRoom extends DurableObject<Env> {
  private readonly core: LeagueRoomCore;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.core = new LeagueRoomCore(ctx, env);
  }

  join(
    userId: string,
    displayName: string,
    weekId: string,
    tier: LeagueTier,
    badgeIDs?: BadgeID[],
  ): Promise<RoomJoinResult> {
    return this.core.join(userId, displayName, weekId, tier, badgeIDs);
  }

  submitEvents(
    userId: string,
    events: LeaderboardXPEvent[],
  ): Promise<RoomJoinResult> {
    return this.core.submitEvents(userId, events);
  }

  snapshot(): LeaderboardSnapshot {
    return this.core.snapshot();
  }

  removeMember(userId: string): Promise<void> {
    return this.core.removeMember(userId);
  }

  fetch(request: Request): Response {
    return this.core.fetch(request);
  }

  webSocketMessage(
    webSocket: WebSocket,
    message: string | ArrayBuffer,
  ): void {
    this.core.webSocketMessage(webSocket, message);
  }

  webSocketClose(
    webSocket: WebSocket,
    code: number,
    reason: string,
    wasClean: boolean,
  ): Promise<void> {
    return this.core.webSocketClose(webSocket, code, reason, wasClean);
  }

  webSocketError(webSocket: WebSocket): Promise<void> {
    return this.core.webSocketError(webSocket);
  }

  alarm(): Promise<void> {
    return this.core.alarm();
  }
}
