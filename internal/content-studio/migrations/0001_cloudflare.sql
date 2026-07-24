CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS competitors (id TEXT PRIMARY KEY, app_id TEXT, name TEXT NOT NULL, country TEXT NOT NULL DEFAULT 'US', sort_order INTEGER NOT NULL DEFAULT 0, data_json TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS idx_competitors_app_id ON competitors(app_id) WHERE app_id IS NOT NULL AND app_id != '';
CREATE INDEX IF NOT EXISTS idx_competitors_country ON competitors(country);

CREATE TABLE IF NOT EXISTS acquisition_apps (id TEXT PRIMARY KEY, name TEXT NOT NULL, bundle_id TEXT, app_store_id TEXT, platform TEXT NOT NULL DEFAULT 'ios', category TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS acquisition_events (id TEXT PRIMARY KEY, app_id TEXT NOT NULL, date TEXT NOT NULL, channel TEXT NOT NULL, source TEXT NOT NULL DEFAULT '', campaign TEXT NOT NULL DEFAULT '', country TEXT NOT NULL DEFAULT 'US', installs INTEGER NOT NULL DEFAULT 0, trials INTEGER NOT NULL DEFAULT 0, payers INTEGER NOT NULL DEFAULT 0, revenue_usd REAL NOT NULL DEFAULT 0, spend_usd REAL NOT NULL DEFAULT 0, confidence TEXT NOT NULL DEFAULT 'manual', evidence_url TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_acquisition_events_app_date ON acquisition_events(app_id, date);
CREATE INDEX IF NOT EXISTS idx_acquisition_events_channel ON acquisition_events(channel);
CREATE TABLE IF NOT EXISTS acquisition_sources (id TEXT PRIMARY KEY, app_id TEXT NOT NULL, provider TEXT NOT NULL, status TEXT NOT NULL, coverage TEXT NOT NULL DEFAULT '', last_sync_at TEXT NOT NULL DEFAULT '', credentials_hint TEXT NOT NULL DEFAULT '', next_step TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS acquisition_audits (id TEXT PRIMARY KEY, app_id TEXT NOT NULL, scope TEXT NOT NULL, status TEXT NOT NULL, score INTEGER, generated_at TEXT NOT NULL, findings_json TEXT NOT NULL DEFAULT '[]', notes TEXT NOT NULL DEFAULT '');

CREATE TABLE IF NOT EXISTS ad_personas (id TEXT PRIMARY KEY, data_json TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS ad_briefs (id TEXT PRIMARY KEY, data_json TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS ad_jobs (id TEXT PRIMARY KEY, data_json TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS ad_renders (id TEXT PRIMARY KEY, data_json TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);

CREATE TABLE IF NOT EXISTS discovered_content (id TEXT PRIMARY KEY, channel TEXT NOT NULL, external_id TEXT NOT NULL DEFAULT '', competitor_id TEXT NOT NULL DEFAULT '', competitor_name TEXT NOT NULL DEFAULT '', url TEXT NOT NULL DEFAULT '', hook TEXT NOT NULL DEFAULT '', caption TEXT NOT NULL DEFAULT '', format TEXT NOT NULL DEFAULT '', thumbnail_url TEXT NOT NULL DEFAULT '', video_url TEXT NOT NULL DEFAULT '', thumb_file TEXT NOT NULL DEFAULT '', posted_at TEXT NOT NULL DEFAULT '', start_at TEXT NOT NULL DEFAULT '', stop_at TEXT NOT NULL DEFAULT '', days_active INTEGER, views INTEGER, likes INTEGER, comments INTEGER, shares INTEGER, engagement REAL, extra_json TEXT NOT NULL DEFAULT '{}', first_seen_at TEXT NOT NULL, last_seen_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_discovered_channel ON discovered_content(channel);
CREATE INDEX IF NOT EXISTS idx_discovered_competitor ON discovered_content(competitor_id);

CREATE TABLE IF NOT EXISTS brand_profile (id TEXT PRIMARY KEY, name TEXT NOT NULL, tagline TEXT NOT NULL DEFAULT '', positioning TEXT NOT NULL DEFAULT '', promise TEXT NOT NULL DEFAULT '', primary_cta TEXT NOT NULL DEFAULT '', values_json TEXT NOT NULL DEFAULT '[]', guardrails_json TEXT NOT NULL DEFAULT '[]', proof_points_json TEXT NOT NULL DEFAULT '[]', notes TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS content_angles (id TEXT PRIMARY KEY, title TEXT NOT NULL, pillar TEXT NOT NULL DEFAULT '', description TEXT NOT NULL DEFAULT '', examples_json TEXT NOT NULL DEFAULT '[]', hook_examples_json TEXT NOT NULL DEFAULT '[]', cta TEXT NOT NULL DEFAULT '', sort_order INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_content_angles_sort ON content_angles(sort_order, title);
CREATE TABLE IF NOT EXISTS tone_rules (id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'do', rule TEXT NOT NULL, examples_json TEXT NOT NULL DEFAULT '[]', sort_order INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_tone_rules_sort ON tone_rules(sort_order, name);
CREATE TABLE IF NOT EXISTS customer_segments (id TEXT PRIMARY KEY, name TEXT NOT NULL, pain_points_json TEXT NOT NULL DEFAULT '[]', koala_angles_json TEXT NOT NULL DEFAULT '[]', content_notes TEXT NOT NULL DEFAULT '', sort_order INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_customer_segments_sort ON customer_segments(sort_order, name);

CREATE TABLE IF NOT EXISTS ideas (id TEXT PRIMARY KEY, title TEXT NOT NULL DEFAULT '', source_url TEXT NOT NULL DEFAULT '', platform TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'Inbox', format TEXT NOT NULL DEFAULT '', creator TEXT NOT NULL DEFAULT '', hook TEXT NOT NULL DEFAULT '', angle TEXT NOT NULL DEFAULT '', cta TEXT NOT NULL DEFAULT '', description TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', hashtags_json TEXT NOT NULL DEFAULT '[]', music_title TEXT NOT NULL DEFAULT '', thumbnail_url TEXT NOT NULL DEFAULT '', metadata_source TEXT NOT NULL DEFAULT '', metadata_warnings_json TEXT NOT NULL DEFAULT '[]', source_content_id TEXT NOT NULL DEFAULT '', brief_id TEXT NOT NULL DEFAULT '', source_channel TEXT NOT NULL DEFAULT '', source_external_id TEXT NOT NULL DEFAULT '', source_competitor_id TEXT NOT NULL DEFAULT '', source_competitor_name TEXT NOT NULL DEFAULT '', source_metadata_json TEXT NOT NULL DEFAULT '{}', x REAL, y REAL, created_at TEXT NOT NULL DEFAULT '', updated_at TEXT NOT NULL DEFAULT '');
CREATE INDEX IF NOT EXISTS idx_ideas_status ON ideas(status);
CREATE INDEX IF NOT EXISTS idx_ideas_source_content ON ideas(source_content_id);
CREATE INDEX IF NOT EXISTS idx_ideas_source_url ON ideas(source_url);
CREATE INDEX IF NOT EXISTS idx_ideas_brief ON ideas(brief_id);

CREATE TABLE IF NOT EXISTS blitz_decisions (id TEXT PRIMARY KEY, card_id TEXT NOT NULL, source_content_id TEXT NOT NULL DEFAULT '', verdict TEXT NOT NULL, idea_id TEXT NOT NULL DEFAULT '', card_json TEXT NOT NULL DEFAULT '{}', edit_json TEXT NOT NULL DEFAULT '{}', created_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_blitz_card ON blitz_decisions(card_id);
CREATE INDEX IF NOT EXISTS idx_blitz_source ON blitz_decisions(source_content_id);
CREATE INDEX IF NOT EXISTS idx_blitz_verdict ON blitz_decisions(verdict);
CREATE TABLE IF NOT EXISTS blitz_generations (card_id TEXT NOT NULL, slot TEXT NOT NULL DEFAULT 'cover', url TEXT NOT NULL DEFAULT '', remote_url TEXT NOT NULL DEFAULT '', prompt TEXT NOT NULL DEFAULT '', model TEXT NOT NULL DEFAULT '', format TEXT NOT NULL DEFAULT '', metadata_json TEXT NOT NULL DEFAULT '{}', created_at TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY (card_id, slot));
CREATE TABLE IF NOT EXISTS blitz_cards (id TEXT PRIMARY KEY, source_content_id TEXT NOT NULL DEFAULT '', card_json TEXT NOT NULL DEFAULT '{}', model TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL);
CREATE INDEX IF NOT EXISTS idx_blitz_cards_source ON blitz_cards(source_content_id);
