import {
  AuthRequestError,
  verifyAccessToken,
} from "./auth.ts";
import type { LeagueRoom } from "./league-room.ts";

const JOIN_PATH = "/v1/leaderboard/join";
const EVENTS_PATH = "/v1/leaderboard/xp-events";
const SNAPSHOT_PATH = "/v1/leaderboard/snapshot";
const LIVE_PATH = "/v1/leaderboard/live";
const MEMBERSHIP_PATH = "/v1/leaderboard/membership";
const MAX_REQUEST_BYTES = 96_000;
const MAX_EVENTS_PER_REQUEST = 100;
const MAXIMUM_XP_PER_DAY = 80;
const ROOM_RETENTION_DAYS = 42;
const TIERS = ["seedling", "sprout", "canopy", "moonlight"] as const;
const BADGE_IDS = [
  "first-night",
  "top-marks",
  "first-spark",
  "week-streak",
  "rhythm-keeper",
  "moon-keeper",
  "deep-diver",
  "goal-getter",
  "well-rested",
  "marathon",
  "routine-pro",
  "dedicated",
  "early-bedtime",
  "consistent-wake-time",
  "quiet-night",
] as const;
const REWARD_XP = {
  quest: 10,
  sleepTracking: 10,
  wakeMission: 30,
  morningCheckIn: 10,
  completeNightBonus: 20,
} as const;

export type LeagueTier = typeof TIERS[number];
export type BadgeID = typeof BADGE_IDS[number];
type RewardKind = keyof typeof REWARD_XP;

interface LeagueMembershipRow {
  user_id: string;
  week_id: string;
  tier: LeagueTier;
  display_name: string;
}

interface UserRow {
  id: string;
  display_name: string | null;
}

interface JoinRequestBody {
  tier: LeagueTier;
  displayName?: string;
  badgeIDs?: BadgeID[];
}

export interface LeaderboardXPEvent {
  source_event_id: string;
  day_id: string;
  reward_kind: RewardKind;
}

interface XPEventsRequestBody {
  events: LeaderboardXPEvent[];
}

interface MemberRow {
  [key: string]: SqlStorageValue;
  user_id: string;
  public_id: string;
  display_name: string;
  xp: number;
  joined_at: number;
  updated_at: number;
}

interface DailyXPRow {
  [key: string]: SqlStorageValue;
  xp: number | null;
}

interface BadgeRow {
  [key: string]: SqlStorageValue;
  user_id: string;
  badge_id: BadgeID;
  position: number;
}

interface ExistingEventRow {
  [key: string]: SqlStorageValue;
  source_event_id: string;
}

interface RoomMetadataRow {
  [key: string]: SqlStorageValue;
  week_id: string;
  tier: LeagueTier;
}

interface SocketAttachment {
  viewerMemberId: string;
}

export interface LeaderboardMember {
  id: string;
  rank: number;
  display_name: string;
  xp: number;
  online: boolean;
  updated_at: string;
  badge_ids: BadgeID[];
}

export interface LeaderboardSnapshot {
  type: "snapshot";
  week_id: string;
  tier: LeagueTier;
  updated_at: string;
  members: LeaderboardMember[];
  viewer_member_id?: string;
}

export interface RoomJoinResult {
  viewerMemberId: string;
  snapshot: LeaderboardSnapshot;
}

class LeaderboardRequestError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function isLeaderboardRoute(pathname: string): boolean {
  return pathname === JOIN_PATH
    || pathname === EVENTS_PATH
    || pathname === SNAPSHOT_PATH
    || pathname === LIVE_PATH
    || pathname === MEMBERSHIP_PATH;
}

export async function handleLeaderboardRequest(
  request: Request,
  env: Env,
  requestId: string,
  requestStarted: number,
): Promise<Response> {
  const pathname = new URL(request.url).pathname;

  try {
    const { subject: userId } = await verifyAccessToken(request, env);
    await enforceLeaderboardRateLimit(userId, env);

    if (pathname === JOIN_PATH && request.method === "POST") {
      const body = parseJoinRequest(
        await readTextLimited(request, MAX_REQUEST_BYTES),
      );
      const room = await joinCurrentRoom(
        env,
        userId,
        body.tier,
        body.displayName,
        body.badgeIDs,
      );
      return leaderboardJSONResponse(
        withViewer(room.snapshot, room.viewerMemberId),
        200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === EVENTS_PATH && request.method === "POST") {
      const body = parseXPEventsRequest(
        await readTextLimited(request, MAX_REQUEST_BYTES),
      );
      const membership = await requireCurrentMembership(env, userId);
      body.events.forEach((event) => {
        validateXPEvent(event, membership.week_id);
      });
      const stub = roomStub(env, membership);
      const result = await stub.submitEvents(userId, body.events);
      return leaderboardJSONResponse(
        withViewer(result.snapshot, result.viewerMemberId),
        200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === SNAPSHOT_PATH && request.method === "GET") {
      const membership = await requireCurrentMembership(env, userId);
      const stub = roomStub(env, membership);
      const result = await stub.join(
        userId,
        membership.display_name,
        membership.week_id,
        membership.tier,
      );
      return leaderboardJSONResponse(
        withViewer(result.snapshot, result.viewerMemberId),
        200,
        requestId,
        requestStarted,
      );
    }

    if (pathname === LIVE_PATH && request.method === "GET") {
      if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
        throw new LeaderboardRequestError(
          426,
          "websocket_required",
          "A WebSocket upgrade is required.",
        );
      }

      const membership = await requireCurrentMembership(env, userId);
      const stub = roomStub(env, membership);
      const joined = await stub.join(
        userId,
        membership.display_name,
        membership.week_id,
        membership.tier,
      );
      const headers = new Headers();
      headers.set("Upgrade", "websocket");
      headers.set("X-Koala-Viewer-Member-ID", joined.viewerMemberId);
      return stub.fetch(
        new Request("https://league-room.internal/live", {
          headers,
        }),
      );
    }

    if (pathname === MEMBERSHIP_PATH && request.method === "DELETE") {
      await removeLeaderboardMemberships(userId, env);
      return new Response(null, {
        status: 204,
        headers: leaderboardSecurityHeaders(requestId),
      });
    }

    throw new LeaderboardRequestError(404, "not_found", "Not found.");
  } catch (error) {
    const failure = normalizeError(error);
    logLeaderboardResult(
      request,
      requestId,
      failure.code,
      failure.status,
      requestStarted,
    );
    return leaderboardJSONResponse(
      {
        error: failure.message,
        code: failure.code,
        request_id: requestId,
      },
      failure.status,
      requestId,
      requestStarted,
    );
  }
}

export async function removeLeaderboardMemberships(
  userId: string,
  env: Env,
): Promise<void> {
  const memberships = await env.ACCOUNTS_DB.prepare(
    `SELECT user_id, week_id, tier, display_name
     FROM leaderboard_memberships
     WHERE user_id = ?`,
  ).bind(userId).all<LeagueMembershipRow>();

  for (const membership of memberships.results) {
    await roomStub(env, membership).removeMember(userId);
  }

  await env.ACCOUNTS_DB.prepare(
    "DELETE FROM leaderboard_memberships WHERE user_id = ?",
  ).bind(userId).run();
}

export async function cleanupExpiredLeaderboardMemberships(
  env: Env,
  now = new Date(),
): Promise<void> {
  const cutoff = Math.floor(now.getTime() / 1_000) - ROOM_RETENTION_DAYS * 86_400;
  await env.ACCOUNTS_DB.prepare(
    "DELETE FROM leaderboard_memberships WHERE joined_at < ?",
  ).bind(cutoff).run();
}

export class LeagueRoomCore {
  private readonly ctx: DurableObjectState;
  private readonly env: Env;

  constructor(ctx: DurableObjectState, env: Env) {
    this.ctx = ctx;
    this.env = env;
    ctx.blockConcurrencyWhile(async () => {
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS room_metadata (
          singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
          week_id TEXT NOT NULL,
          tier TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS members (
          user_id TEXT PRIMARY KEY NOT NULL,
          public_id TEXT UNIQUE NOT NULL,
          display_name TEXT NOT NULL,
          xp INTEGER NOT NULL DEFAULT 0,
          joined_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS members_rank_idx
          ON members(xp DESC, joined_at ASC, public_id ASC);
        CREATE TABLE IF NOT EXISTS member_badges (
          user_id TEXT NOT NULL,
          badge_id TEXT NOT NULL,
          position INTEGER NOT NULL,
          PRIMARY KEY (user_id, badge_id)
        );
        CREATE INDEX IF NOT EXISTS member_badges_user_position_idx
          ON member_badges(user_id, position ASC);
        CREATE TABLE IF NOT EXISTS xp_events (
          user_id TEXT NOT NULL,
          source_event_id TEXT NOT NULL,
          day_id TEXT NOT NULL,
          reward_kind TEXT NOT NULL,
          awarded_xp INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          PRIMARY KEY (user_id, source_event_id)
        );
        CREATE INDEX IF NOT EXISTS xp_events_user_day_idx
          ON xp_events(user_id, day_id);
      `);
    });
  }

  async join(
    userId: string,
    displayName: string,
    weekId: string,
    tier: LeagueTier,
    badgeIDs?: BadgeID[],
  ): Promise<RoomJoinResult> {
    this.assertRoomIdentity(weekId, tier);
    const now = epochSeconds();
    const existing = this.memberForUser(userId);
    const publicId = existing?.public_id ?? crypto.randomUUID();
    const joinedAt = existing?.joined_at ?? now;
    const safeDisplayName = cleanDisplayName(displayName) ?? "Koala";

    this.ctx.storage.sql.exec(
      `INSERT INTO members (
         user_id, public_id, display_name, xp, joined_at, updated_at
       ) VALUES (?, ?, ?, 0, ?, ?)
       ON CONFLICT(user_id) DO UPDATE SET
         display_name = excluded.display_name,
         updated_at = excluded.updated_at`,
      userId,
      publicId,
      safeDisplayName,
      joinedAt,
      now,
    );
    if (badgeIDs !== undefined) {
      this.ctx.storage.sql.exec(
        "DELETE FROM member_badges WHERE user_id = ?",
        userId,
      );
      badgeIDs.forEach((badgeID, position) => {
        this.ctx.storage.sql.exec(
          `INSERT INTO member_badges (user_id, badge_id, position)
           VALUES (?, ?, ?)`,
          userId,
          badgeID,
          position,
        );
      });
    }

    await this.ensureRetentionAlarm(weekId);
    const snapshot = this.snapshot();
    await this.broadcastSnapshot(snapshot);
    return { viewerMemberId: publicId, snapshot };
  }

  async submitEvents(
    userId: string,
    events: LeaderboardXPEvent[],
  ): Promise<RoomJoinResult> {
    const member = this.memberForUser(userId);
    if (!member) {
      throw new LeaderboardRequestError(
        409,
        "league_not_joined",
        "Join this week’s league before syncing XP.",
      );
    }

    const metadata = this.roomMetadata();
    if (!metadata) {
      throw new Error("League room metadata is missing.");
    }

    const now = epochSeconds();
    await this.ctx.storage.transaction(async () => {
      for (const event of events) {
        validateXPEvent(event, metadata.week_id);
        const existing = this.ctx.storage.sql.exec<ExistingEventRow>(
          `SELECT source_event_id
           FROM xp_events
           WHERE user_id = ? AND source_event_id = ?
           LIMIT 1`,
          userId,
          event.source_event_id,
        ).toArray()[0];
        if (existing) continue;

        const daily = this.ctx.storage.sql.exec<DailyXPRow>(
          `SELECT COALESCE(SUM(awarded_xp), 0) AS xp
           FROM xp_events
           WHERE user_id = ? AND day_id = ?`,
          userId,
          event.day_id,
        ).one();
        const currentDayXP = Number(daily.xp ?? 0);
        const requestedXP = REWARD_XP[event.reward_kind];
        const awardedXP = Math.min(
          requestedXP,
          Math.max(0, MAXIMUM_XP_PER_DAY - currentDayXP),
        );

        this.ctx.storage.sql.exec(
          `INSERT INTO xp_events (
             user_id, source_event_id, day_id, reward_kind, awarded_xp, created_at
           ) VALUES (?, ?, ?, ?, ?, ?)`,
          userId,
          event.source_event_id,
          event.day_id,
          event.reward_kind,
          awardedXP,
          now,
        );
        if (awardedXP > 0) {
          this.ctx.storage.sql.exec(
            `UPDATE members
             SET xp = xp + ?, updated_at = ?
             WHERE user_id = ?`,
            awardedXP,
            now,
            userId,
          );
        }
      }
    });

    const snapshot = this.snapshot();
    await this.broadcastSnapshot(snapshot);
    return { viewerMemberId: member.public_id, snapshot };
  }

  snapshot(): LeaderboardSnapshot {
    const metadata = this.roomMetadata();
    if (!metadata) {
      throw new LeaderboardRequestError(
        404,
        "league_not_found",
        "This league has not started yet.",
      );
    }
    const rows = this.ctx.storage.sql.exec<MemberRow>(
      `SELECT user_id, public_id, display_name, xp, joined_at, updated_at
       FROM members
       ORDER BY xp DESC, joined_at ASC, public_id ASC`,
    ).toArray();
    const badgeRows = this.ctx.storage.sql.exec<BadgeRow>(
      `SELECT user_id, badge_id, position
       FROM member_badges
       ORDER BY user_id ASC, position ASC`,
    ).toArray();
    const badgesByUser = new Map<string, BadgeID[]>();
    badgeRows.forEach((row) => {
      const badges = badgesByUser.get(row.user_id) ?? [];
      badges.push(row.badge_id);
      badgesByUser.set(row.user_id, badges);
    });
    const connectedIDs = new Set(
      this.ctx.getWebSockets()
        .map((socket) => (
          socket.deserializeAttachment() as SocketAttachment | null
        )?.viewerMemberId)
        .filter((memberId): memberId is string => Boolean(memberId)),
    );

    return {
      type: "snapshot",
      week_id: metadata.week_id,
      tier: metadata.tier,
      updated_at: new Date().toISOString(),
      members: rows.map((row, index) => ({
        id: row.public_id,
        rank: index + 1,
        display_name: row.display_name,
        xp: row.xp,
        online: connectedIDs.has(row.public_id),
        updated_at: new Date(row.updated_at * 1_000).toISOString(),
        badge_ids: badgesByUser.get(row.user_id) ?? [],
      })),
    };
  }

  async removeMember(userId: string): Promise<void> {
    const member = this.memberForUser(userId);
    if (!member) return;

    for (const socket of this.ctx.getWebSockets(`member:${member.public_id}`)) {
      socket.close(1000, "League membership ended");
    }
    this.ctx.storage.sql.exec(
      "DELETE FROM xp_events WHERE user_id = ?",
      userId,
    );
    this.ctx.storage.sql.exec(
      "DELETE FROM member_badges WHERE user_id = ?",
      userId,
    );
    this.ctx.storage.sql.exec(
      "DELETE FROM members WHERE user_id = ?",
      userId,
    );

    if (this.roomMetadata()) {
      await this.broadcastSnapshot(this.snapshot());
    }
  }

  fetch(request: Request): Response {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("WebSocket upgrade required", { status: 426 });
    }
    const viewerMemberId = request.headers
      .get("X-Koala-Viewer-Member-ID")
      ?.trim();
    if (!viewerMemberId || !this.memberForPublicID(viewerMemberId)) {
      return new Response("Unknown league member", { status: 401 });
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.serializeAttachment({ viewerMemberId } satisfies SocketAttachment);
    this.ctx.acceptWebSocket(server, [`member:${viewerMemberId}`]);
    server.send(JSON.stringify(withViewer(this.snapshot(), viewerMemberId)));
    void this.broadcastSnapshot(this.snapshot());

    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(webSocket: WebSocket, message: string | ArrayBuffer): void {
    if (typeof message === "string" && message === "ping") {
      webSocket.send("pong");
    }
  }

  async webSocketClose(
    webSocket: WebSocket,
    code: number,
    reason: string,
    wasClean: boolean,
  ): Promise<void> {
    webSocket.close(code, reason);
    if (this.roomMetadata()) {
      await this.broadcastSnapshot(this.snapshot());
    }
    void wasClean;
  }

  async webSocketError(webSocket: WebSocket): Promise<void> {
    webSocket.close(1011, "Live connection failed");
    if (this.roomMetadata()) {
      await this.broadcastSnapshot(this.snapshot());
    }
  }

  async alarm(): Promise<void> {
    for (const socket of this.ctx.getWebSockets()) {
      socket.close(1001, "League week archived");
    }
    await this.ctx.storage.deleteAll();
  }

  private assertRoomIdentity(weekId: string, tier: LeagueTier): void {
    const metadata = this.roomMetadata();
    if (!metadata) {
      this.ctx.storage.sql.exec(
        `INSERT INTO room_metadata (singleton, week_id, tier)
         VALUES (1, ?, ?)`,
        weekId,
        tier,
      );
      return;
    }
    if (metadata.week_id !== weekId || metadata.tier !== tier) {
      throw new Error("League room identity does not match its binding.");
    }
  }

  private roomMetadata(): RoomMetadataRow | null {
    return this.ctx.storage.sql.exec<RoomMetadataRow>(
      "SELECT week_id, tier FROM room_metadata WHERE singleton = 1",
    ).toArray()[0] ?? null;
  }

  private memberForUser(userId: string): MemberRow | null {
    return this.ctx.storage.sql.exec<MemberRow>(
      `SELECT user_id, public_id, display_name, xp, joined_at, updated_at
       FROM members
      WHERE user_id = ?
       LIMIT 1`,
      userId,
    ).toArray()[0] ?? null;
  }

  private memberForPublicID(publicId: string): MemberRow | null {
    return this.ctx.storage.sql.exec<MemberRow>(
      `SELECT user_id, public_id, display_name, xp, joined_at, updated_at
       FROM members
       WHERE public_id = ?
       LIMIT 1`,
      publicId,
    ).toArray()[0] ?? null;
  }

  private async broadcastSnapshot(snapshot: LeaderboardSnapshot): Promise<void> {
    for (const socket of this.ctx.getWebSockets()) {
      const attachment = socket.deserializeAttachment() as SocketAttachment | null;
      if (!attachment) continue;
      try {
        socket.send(
          JSON.stringify(withViewer(snapshot, attachment.viewerMemberId)),
        );
      } catch {
        socket.close(1011, "Live update failed");
      }
    }
  }

  private async ensureRetentionAlarm(weekId: string): Promise<void> {
    if (await this.ctx.storage.getAlarm() !== null) return;
    const weekStart = new Date(`${weekId}T00:00:00.000Z`);
    const archiveAt = new Date(
      weekStart.getTime() + ROOM_RETENTION_DAYS * 86_400_000,
    );
    await this.ctx.storage.setAlarm(archiveAt);
  }
}

async function joinCurrentRoom(
  env: Env,
  userId: string,
  requestedTier: LeagueTier,
  requestedDisplayName?: string,
  requestedBadgeIDs?: BadgeID[],
): Promise<RoomJoinResult> {
  const weekId = currentISOWeekID();
  const user = await getUser(env.ACCOUNTS_DB, userId);
  if (!user) {
    throw new AuthRequestError(
      401,
      "invalid_session",
      "The account session is no longer valid.",
    );
  }

  const displayName = cleanDisplayName(requestedDisplayName)
    ?? cleanDisplayName(user.display_name)
    ?? "Koala";
  await env.ACCOUNTS_DB.prepare(
    `INSERT OR IGNORE INTO leaderboard_memberships (
       user_id, week_id, tier, display_name, joined_at
     ) VALUES (?, ?, ?, ?, ?)`,
  ).bind(userId, weekId, requestedTier, displayName, epochSeconds()).run();
  await env.ACCOUNTS_DB.prepare(
    `UPDATE leaderboard_memberships
     SET display_name = ?
     WHERE user_id = ? AND week_id = ?`,
  ).bind(displayName, userId, weekId).run();
  const membership = await membershipForWeek(env.ACCOUNTS_DB, userId, weekId);
  if (!membership) {
    throw new Error("League membership could not be created.");
  }

  return roomStub(env, membership).join(
    userId,
    displayName,
    weekId,
    membership.tier,
    requestedBadgeIDs,
  );
}

async function requireCurrentMembership(
  env: Env,
  userId: string,
): Promise<LeagueMembershipRow> {
  const membership = await membershipForWeek(
    env.ACCOUNTS_DB,
    userId,
    currentISOWeekID(),
  );
  if (!membership) {
    throw new LeaderboardRequestError(
      409,
      "league_not_joined",
      "Join this week’s league first.",
    );
  }
  return membership;
}

async function membershipForWeek(
  database: D1Database,
  userId: string,
  weekId: string,
): Promise<LeagueMembershipRow | null> {
  return database.prepare(
    `SELECT user_id, week_id, tier, display_name
     FROM leaderboard_memberships
     WHERE user_id = ? AND week_id = ?
     LIMIT 1`,
  ).bind(userId, weekId).first<LeagueMembershipRow>();
}

function roomStub(
  env: Env,
  membership: Pick<LeagueMembershipRow, "week_id" | "tier">,
): DurableObjectStub<LeagueRoom> {
  return env.LEAGUE_ROOMS.getByName(
    `${membership.week_id}:${membership.tier}`,
  );
}

async function getUser(
  database: D1Database,
  userId: string,
): Promise<UserRow | null> {
  return database.prepare(
    `SELECT id, display_name
     FROM users
     WHERE id = ?
     LIMIT 1`,
  ).bind(userId).first<UserRow>();
}

async function enforceLeaderboardRateLimit(
  userId: string,
  env: Env,
): Promise<void> {
  const result = await env.LEADERBOARD_RATE_LIMITER.limit({
    key: userId,
  });
  if (!result.success) {
    throw new LeaderboardRequestError(
      429,
      "rate_limited",
      "The live leaderboard is busy. Try again in a moment.",
    );
  }
}

function parseJoinRequest(text: string): JoinRequestBody {
  const value = parseJSONObject(text);
  const tier = value.tier;
  if (typeof tier !== "string" || !isLeagueTier(tier)) {
    throw new LeaderboardRequestError(
      400,
      "invalid_tier",
      "Choose a valid league tier.",
    );
  }
  if (
    value.display_name !== undefined
    && typeof value.display_name !== "string"
  ) {
    throw new LeaderboardRequestError(
      400,
      "invalid_display_name",
      "Display name must be text.",
    );
  }
  let badgeIDs: BadgeID[] | undefined;
  if (value.badge_ids !== undefined) {
    if (
      !Array.isArray(value.badge_ids)
      || value.badge_ids.length > BADGE_IDS.length
      || value.badge_ids.some((badgeID) => (
        typeof badgeID !== "string" || !isBadgeID(badgeID)
      ))
    ) {
      throw new LeaderboardRequestError(
        400,
        "invalid_badges",
        "Badge IDs must be recognized Koala achievement badges.",
      );
    }
    badgeIDs = [...new Set(value.badge_ids as BadgeID[])];
  }
  return {
    tier,
    displayName: cleanDisplayName(value.display_name),
    badgeIDs,
  };
}

function parseXPEventsRequest(text: string): XPEventsRequestBody {
  const value = parseJSONObject(text);
  if (!Array.isArray(value.events) || value.events.length > MAX_EVENTS_PER_REQUEST) {
    throw new LeaderboardRequestError(
      400,
      "invalid_events",
      `Send between 0 and ${MAX_EVENTS_PER_REQUEST} XP events.`,
    );
  }
  const events = value.events.map((event) => {
    if (!isJSONObject(event)) {
      throw new LeaderboardRequestError(
        400,
        "invalid_event",
        "Each XP event must be an object.",
      );
    }
    const sourceEventID = event.source_event_id;
    const dayID = event.day_id;
    const rewardKind = event.reward_kind;
    if (
      typeof sourceEventID !== "string"
      || typeof dayID !== "string"
      || typeof rewardKind !== "string"
      || !isRewardKind(rewardKind)
    ) {
      throw new LeaderboardRequestError(
        400,
        "invalid_event",
        "Each XP event needs a source ID, day ID, and known reward kind.",
      );
    }
    return {
      source_event_id: sourceEventID,
      day_id: dayID,
      reward_kind: rewardKind,
    };
  });
  return { events };
}

function validateXPEvent(event: LeaderboardXPEvent, weekId: string): void {
  if (
    event.source_event_id.length < 1
    || event.source_event_id.length > 180
    || !/^[A-Za-z0-9:_./-]+$/.test(event.source_event_id)
  ) {
    throw new LeaderboardRequestError(
      400,
      "invalid_source_event_id",
      "An XP source ID is invalid.",
    );
  }
  if (!isDayInWeek(event.day_id, weekId)) {
    throw new LeaderboardRequestError(
      400,
      "event_outside_week",
      "Only XP earned during the current league week can be synced.",
    );
  }
}

function isDayInWeek(dayId: string, weekId: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dayId)) return false;
  const day = new Date(`${dayId}T12:00:00.000Z`);
  const week = new Date(`${weekId}T12:00:00.000Z`);
  if (Number.isNaN(day.getTime()) || Number.isNaN(week.getTime())) return false;
  const offset = Math.round((day.getTime() - week.getTime()) / 86_400_000);
  return offset >= 0 && offset <= 6;
}

function currentISOWeekID(date = new Date()): string {
  const start = new Date(Date.UTC(
    date.getUTCFullYear(),
    date.getUTCMonth(),
    date.getUTCDate(),
  ));
  const mondayOffset = (start.getUTCDay() + 6) % 7;
  start.setUTCDate(start.getUTCDate() - mondayOffset);
  return start.toISOString().slice(0, 10);
}

function cleanDisplayName(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const cleaned = value.trim().replace(/\s+/g, " ");
  if (!cleaned) return undefined;
  return Array.from(cleaned).slice(0, 30).join("");
}

function withViewer(
  snapshot: LeaderboardSnapshot,
  viewerMemberId: string,
): LeaderboardSnapshot {
  return { ...snapshot, viewer_member_id: viewerMemberId };
}

function isLeagueTier(value: string): value is LeagueTier {
  return (TIERS as readonly string[]).includes(value);
}

function isBadgeID(value: string): value is BadgeID {
  return (BADGE_IDS as readonly string[]).includes(value);
}

function isRewardKind(value: string): value is RewardKind {
  return Object.hasOwn(REWARD_XP, value);
}

function isJSONObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseJSONObject(text: string): Record<string, unknown> {
  try {
    const value: unknown = JSON.parse(text);
    if (!isJSONObject(value)) throw new Error("Expected an object");
    return value;
  } catch {
    throw new LeaderboardRequestError(
      400,
      "invalid_json",
      "The request body must be valid JSON.",
    );
  }
}

async function readTextLimited(
  request: Request,
  maximumBytes: number,
): Promise<string> {
  const contentType = request.headers.get("Content-Type")?.toLowerCase() ?? "";
  if (!contentType.startsWith("application/json")) {
    throw new LeaderboardRequestError(
      415,
      "unsupported_content_type",
      "Content-Type must be application/json.",
    );
  }
  const contentLength = Number(request.headers.get("Content-Length") ?? "0");
  if (Number.isFinite(contentLength) && contentLength > maximumBytes) {
    throw new LeaderboardRequestError(
      413,
      "request_too_large",
      "The leaderboard request is too large.",
    );
  }
  const text = await request.text();
  if (new TextEncoder().encode(text).byteLength > maximumBytes) {
    throw new LeaderboardRequestError(
      413,
      "request_too_large",
      "The leaderboard request is too large.",
    );
  }
  return text;
}

function normalizeError(error: unknown): {
  status: number;
  code: string;
  message: string;
} {
  if (error instanceof LeaderboardRequestError || error instanceof AuthRequestError) {
    return {
      status: error.status,
      code: error.code,
      message: error.message,
    };
  }
  console.error(JSON.stringify({
    event: "leaderboard_error",
    error: error instanceof Error ? error.message : String(error),
  }));
  return {
    status: 500,
    code: "internal_error",
    message: "The live leaderboard is temporarily unavailable.",
  };
}

function leaderboardJSONResponse(
  body: unknown,
  status: number,
  requestId: string,
  requestStarted: number,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...leaderboardSecurityHeaders(requestId),
      "Content-Type": "application/json; charset=utf-8",
      "Server-Timing": `app;dur=${Math.max(0, performance.now() - requestStarted).toFixed(1)}`,
    },
  });
}

function leaderboardSecurityHeaders(requestId: string): Record<string, string> {
  return {
    "Cache-Control": "no-store",
    "Content-Security-Policy": "default-src 'none'",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Request-ID": requestId,
  };
}

function logLeaderboardResult(
  request: Request,
  requestId: string,
  outcome: string,
  status: number,
  requestStarted: number,
): void {
  console.log(JSON.stringify({
    event: "leaderboard_request",
    method: request.method,
    path: new URL(request.url).pathname,
    request_id: requestId,
    outcome,
    status,
    duration_ms: Math.max(0, performance.now() - requestStarted),
  }));
}

function epochSeconds(): number {
  return Math.floor(Date.now() / 1_000);
}

export const leaderboardTesting = {
  cleanDisplayName,
  currentISOWeekID,
  isDayInWeek,
  parseJoinRequest,
  parseXPEventsRequest,
  validateXPEvent,
};
