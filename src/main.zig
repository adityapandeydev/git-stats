const std = @import("std");
const git_stats = @import("git_stats");
const models = git_stats.models;
const colors = git_stats.colors;
const github_client = git_stats.client;
const themes = git_stats.themes;
const svg_renderer = git_stats.svg;
const streak_renderer = git_stats.streak;
const stats_renderer = git_stats.stats;
const rhythm_renderer = git_stats.rhythm;
const radar_renderer = git_stats.radar;
const velocity_renderer = git_stats.velocity;
const milestones_renderer = git_stats.milestones;
const bento_renderer = git_stats.bento;
const sculpt = git_stats.sculpt;

const CliConfig = struct {
    generate: bool = false,
    card: []const u8 = "languages", // "languages", "streak", "stats", "rhythm", "radar", "velocity", "milestones", or "bento"
    bento: bool = false,
    bento_layout: []const u8 = "auto",
    cards: []const u8 = "",
    timeframe: []const u8 = "all-time", // "all-time" or "this-year"
    tz_offset_hours: f64 = 5.5,
    username: ?[]const u8 = null,
    output: []const u8 = "languages.svg",
    langs_count: usize = 8,
    hide: ?[]const u8 = null,
    theme: []const u8 = "tokyonight",
    layout: []const u8 = "standard",
    columns: usize = 2,
    card_width: u32 = 400,
    card_height: u32 = 0,
    /// "classic", "2d" or "3d".
    style: []const u8 = "classic",
    /// "standard", "tall" (languages) or "wide"; used by the 2d and 3d styles.
    size: []const u8 = "standard",
    /// Null picks the default of the chosen style.
    corner: ?f64 = null,
    border_radius: f64 = 4.5,
    token: ?[]const u8 = null,
    exclude_repo: ?[]const u8 = null,
    title: ?[]const u8 = null,
    hide_title: bool = false,
    hide_border: bool = false,
    animate: bool = true,
    show_sparkline: bool = true,
    svg_icons: bool = false,
    strict_data: bool = false,
    title_color: ?[]const u8 = null,
    text_color: ?[]const u8 = null,
    bg_color: ?[]const u8 = null,
    border_color: ?[]const u8 = null,
};

fn parseDotEnv(allocator: std.mem.Allocator, io: std.Io, cwd: std.Io.Dir) ?std.StringHashMap([]const u8) {
    const content = cwd.readFileAlloc(io, ".env", allocator, .limited(1024 * 1024)) catch return null;
    var map = std.StringHashMap([]const u8).init(allocator);

    var line_iter = std.mem.splitScalar(u8, content, '\n');
    while (line_iter.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r\n");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;

        if (std.mem.indexOfScalar(u8, trimmed, '=')) |eq_idx| {
            const key = std.mem.trim(u8, trimmed[0..eq_idx], " \t\r\n");
            var val = std.mem.trim(u8, trimmed[eq_idx + 1 ..], " \t\r\n");
            val = std.mem.trim(u8, val, "\"'");
            map.put(key, val) catch {};
        }
    }
    return map;
}

fn parseCliArgs(args: []const []const u8) CliConfig {
    var cfg = CliConfig{};
    var i: usize = 1;

    while (i < args.len) : (i += 1) {
        const arg = args[i];

        if (std.mem.eql(u8, arg, "--generate")) {
            cfg.generate = true;
        } else if (std.mem.startsWith(u8, arg, "--card=")) {
            cfg.card = arg["--card=".len..];
        } else if (std.mem.eql(u8, arg, "--card") and i + 1 < args.len) {
            i += 1;
            cfg.card = args[i];
        } else if (std.mem.eql(u8, arg, "--streak")) {
            cfg.card = "streak";
        } else if (std.mem.eql(u8, arg, "--stats")) {
            cfg.card = "stats";
        } else if (std.mem.eql(u8, arg, "--rhythm")) {
            cfg.card = "rhythm";
        } else if (std.mem.eql(u8, arg, "--radar")) {
            cfg.card = "radar";
        } else if (std.mem.eql(u8, arg, "--velocity")) {
            cfg.card = "velocity";
        } else if (std.mem.eql(u8, arg, "--milestones") or std.mem.eql(u8, arg, "--trophies") or std.mem.eql(u8, arg, "--achievements")) {
            cfg.card = "milestones";
        } else if (std.mem.eql(u8, arg, "--bento") or std.mem.eql(u8, arg, "--grid")) {
            cfg.bento = true;
            cfg.card = "bento";
        } else if (std.mem.startsWith(u8, arg, "--bento-layout=")) {
            cfg.bento_layout = arg["--bento-layout=".len..];
        } else if (std.mem.startsWith(u8, arg, "--grid-layout=")) {
            cfg.bento_layout = arg["--grid-layout=".len..];
        } else if (std.mem.startsWith(u8, arg, "--cards=")) {
            cfg.cards = arg["--cards=".len..];
        } else if (std.mem.eql(u8, arg, "--cards") and i + 1 < args.len) {
            i += 1;
            cfg.cards = args[i];
        } else if (std.mem.startsWith(u8, arg, "--tz=")) {
            cfg.tz_offset_hours = std.fmt.parseFloat(f64, arg["--tz=".len..]) catch 5.5;
        } else if (std.mem.eql(u8, arg, "--tz") and i + 1 < args.len) {
            i += 1;
            cfg.tz_offset_hours = std.fmt.parseFloat(f64, args[i]) catch 5.5;
        } else if (std.mem.startsWith(u8, arg, "--tz-offset=")) {
            cfg.tz_offset_hours = std.fmt.parseFloat(f64, arg["--tz-offset=".len..]) catch 5.5;
        } else if (std.mem.startsWith(u8, arg, "--timeframe=")) {
            cfg.timeframe = arg["--timeframe=".len..];
        } else if (std.mem.eql(u8, arg, "--timeframe") and i + 1 < args.len) {
            i += 1;
            cfg.timeframe = args[i];
        } else if (std.mem.startsWith(u8, arg, "--username=")) {
            cfg.username = arg["--username=".len..];
        } else if (std.mem.eql(u8, arg, "--username") and i + 1 < args.len) {
            i += 1;
            cfg.username = args[i];
        } else if (std.mem.startsWith(u8, arg, "--output=")) {
            cfg.output = arg["--output=".len..];
        } else if (std.mem.eql(u8, arg, "--output") and i + 1 < args.len) {
            i += 1;
            cfg.output = args[i];
        } else if (std.mem.startsWith(u8, arg, "--langs-count=")) {
            const val = std.fmt.parseInt(usize, arg["--langs-count=".len..], 10) catch 8;
            cfg.langs_count = @max(6, @min(sculpt.max_languages, val));
        } else if (std.mem.eql(u8, arg, "--langs-count") and i + 1 < args.len) {
            i += 1;
            const val = std.fmt.parseInt(usize, args[i], 10) catch 8;
            cfg.langs_count = @max(6, @min(sculpt.max_languages, val));
        } else if (std.mem.startsWith(u8, arg, "--hide=")) {
            cfg.hide = arg["--hide=".len..];
        } else if (std.mem.eql(u8, arg, "--hide") and i + 1 < args.len) {
            i += 1;
            cfg.hide = args[i];
        } else if (std.mem.startsWith(u8, arg, "--theme=")) {
            cfg.theme = arg["--theme=".len..];
        } else if (std.mem.eql(u8, arg, "--theme") and i + 1 < args.len) {
            i += 1;
            cfg.theme = args[i];
        } else if (std.mem.startsWith(u8, arg, "--style=")) {
            cfg.style = arg["--style=".len..];
        } else if (std.mem.eql(u8, arg, "--style") and i + 1 < args.len) {
            i += 1;
            cfg.style = args[i];
        } else if (std.mem.startsWith(u8, arg, "--size=")) {
            cfg.size = arg["--size=".len..];
        } else if (std.mem.eql(u8, arg, "--size") and i + 1 < args.len) {
            i += 1;
            cfg.size = args[i];
        } else if (std.mem.startsWith(u8, arg, "--layout=")) {
            cfg.layout = arg["--layout=".len..];
        } else if (std.mem.eql(u8, arg, "--layout") and i + 1 < args.len) {
            i += 1;
            cfg.layout = args[i];
        } else if (std.mem.startsWith(u8, arg, "--columns=")) {
            cfg.columns = std.fmt.parseInt(usize, arg["--columns=".len..], 10) catch 2;
        } else if (std.mem.eql(u8, arg, "--columns") and i + 1 < args.len) {
            i += 1;
            cfg.columns = std.fmt.parseInt(usize, args[i], 10) catch 2;
        } else if (std.mem.startsWith(u8, arg, "--card-width=")) {
            cfg.card_width = std.fmt.parseInt(u32, arg["--card-width=".len..], 10) catch 400;
        } else if (std.mem.eql(u8, arg, "--card-width") and i + 1 < args.len) {
            i += 1;
            cfg.card_width = std.fmt.parseInt(u32, args[i], 10) catch 400;
        } else if (std.mem.startsWith(u8, arg, "--card-height=")) {
            cfg.card_height = std.fmt.parseInt(u32, arg["--card-height=".len..], 10) catch 0;
        } else if (std.mem.eql(u8, arg, "--card-height") and i + 1 < args.len) {
            i += 1;
            cfg.card_height = std.fmt.parseInt(u32, args[i], 10) catch 0;
        } else if (std.mem.startsWith(u8, arg, "--border-radius=")) {
            cfg.corner = std.fmt.parseFloat(f64, arg["--border-radius=".len..]) catch null;
        } else if (std.mem.eql(u8, arg, "--border-radius") and i + 1 < args.len) {
            i += 1;
            cfg.corner = std.fmt.parseFloat(f64, args[i]) catch null;
        } else if (std.mem.startsWith(u8, arg, "--token=")) {
            cfg.token = arg["--token=".len..];
        } else if (std.mem.eql(u8, arg, "--token") and i + 1 < args.len) {
            i += 1;
            cfg.token = args[i];
        } else if (std.mem.startsWith(u8, arg, "--exclude-repo=")) {
            cfg.exclude_repo = arg["--exclude-repo=".len..];
        } else if (std.mem.eql(u8, arg, "--exclude-repo") and i + 1 < args.len) {
            i += 1;
            cfg.exclude_repo = args[i];
        } else if (std.mem.startsWith(u8, arg, "--title=")) {
            cfg.title = arg["--title=".len..];
        } else if (std.mem.eql(u8, arg, "--title") and i + 1 < args.len) {
            i += 1;
            cfg.title = args[i];
        } else if (std.mem.eql(u8, arg, "--hide-title")) {
            cfg.hide_title = true;
        } else if (std.mem.eql(u8, arg, "--hide-border")) {
            cfg.hide_border = true;
        } else if (std.mem.eql(u8, arg, "--animate=false")) {
            cfg.animate = false;
        } else if (std.mem.eql(u8, arg, "--animate=true") or std.mem.eql(u8, arg, "--animate")) {
            cfg.animate = true;
        } else if (std.mem.startsWith(u8, arg, "--title-color=")) {
            cfg.title_color = arg["--title-color=".len..];
        } else if (std.mem.startsWith(u8, arg, "--text-color=")) {
            cfg.text_color = arg["--text-color=".len..];
        } else if (std.mem.startsWith(u8, arg, "--bg-color=")) {
            cfg.bg_color = arg["--bg-color=".len..];
        } else if (std.mem.startsWith(u8, arg, "--border-color=")) {
            cfg.border_color = arg["--border-color=".len..];
        } else if (std.mem.eql(u8, arg, "--svg-icons")) {
            cfg.svg_icons = true;
        } else if (std.mem.eql(u8, arg, "--strict-data")) {
            cfg.strict_data = true;
        } else if (std.mem.eql(u8, arg, "--hide-sparkline") or std.mem.eql(u8, arg, "--show-sparkline=false")) {
            cfg.show_sparkline = false;
        } else if (std.mem.eql(u8, arg, "--show-sparkline=true") or std.mem.eql(u8, arg, "--show-sparkline")) {
            cfg.show_sparkline = true;
        }
    }

    if (cfg.corner) |r| {
        if (!std.math.isFinite(r) or r < 0) cfg.corner = null;
    }
    cfg.border_radius = cfg.corner orelse 4.5;
    return cfg;
}

/// Languages without the ones named in --hide.
fn withoutHidden(arena: std.mem.Allocator, user_langs: *const git_stats.models.UserStats, hide: ?[]const u8) !git_stats.models.UserStats {
    var hidden_map = std.StringHashMap(void).init(arena);
    if (hide) |hide_str| {
        var iter = std.mem.splitScalar(u8, hide_str, ',');
        while (iter.next()) |item| {
            const clean = std.mem.trim(u8, item, " \t\r\n");
            if (clean.len > 0) {
                const lower_key = try std.ascii.allocLowerString(arena, clean);
                try hidden_map.put(lower_key, {});
            }
        }
    }
    var filtered_langs: std.ArrayList(git_stats.models.LanguageStat) = .empty;
    for (user_langs.languages) |lang| {
        const lower_name = try std.ascii.allocLowerString(arena, lang.name);
        if (!hidden_map.contains(lower_name)) {
            try filtered_langs.append(arena, lang);
        }
    }
    return git_stats.models.UserStats{
        .username = user_langs.username,
        .total_bytes = user_langs.total_bytes,
        .languages = filtered_langs.items,
    };
}

/// The "2d" and "3d" styles. Their size comes from --size, never from pixels.
fn renderSculpted(arena: std.mem.Allocator, client: *github_client.Client, username: []const u8, token: []const u8, cli: CliConfig, o: sculpt.Options, excluded: []const []const u8) ![]const u8 {
    if (std.mem.eql(u8, cli.card, "streak")) {
        const data = try client.getStreakStats(username, token);
        return sculpt.renderStreak(arena, data, o, cli.show_sparkline);
    } else if (std.mem.eql(u8, cli.card, "stats")) {
        const data = try client.getOverallStats(username, token, cli.timeframe);
        return sculpt.renderStats(arena, data, o);
    } else if (std.mem.eql(u8, cli.card, "rhythm")) {
        const data = try client.getCommitRhythm(username, token, cli.tz_offset_hours);
        return sculpt.renderRhythm(arena, data, o, cli.tz_offset_hours);
    } else if (std.mem.eql(u8, cli.card, "radar")) {
        const data = try client.getDeveloperDNA(username, token, excluded, cli.hide);
        return sculpt.renderDna(arena, data, o);
    } else if (std.mem.eql(u8, cli.card, "velocity")) {
        const data = try client.getVelocityStats(username, token);
        return sculpt.renderPullRequests(arena, data, o);
    } else if (std.mem.eql(u8, cli.card, "milestones") or std.mem.eql(u8, cli.card, "trophies") or std.mem.eql(u8, cli.card, "achievements")) {
        const data = try client.getMilestones(username, token);
        return sculpt.renderMilestones(arena, data, o);
    }
    const all = try client.getUserLanguages(username, token, excluded);
    const data = try withoutHidden(arena, all, cli.hide);
    return sculpt.renderLanguages(arena, &data, o, cli.langs_count);
}

fn renderCardById(
    arena: std.mem.Allocator,
    client_ptr: *github_client.Client,
    username: []const u8,
    auth_token: []const u8,
    card_id: []const u8,
    slot_w: u32,
    slot_h: u32,
    active_theme: themes.Theme,
    cli: CliConfig,
    excluded_repos: []const []const u8,
) ![]const u8 {
    if (std.mem.eql(u8, card_id, "streak")) {
        const streak_stats = try client_ptr.getStreakStats(username, auth_token);
        return try streak_renderer.renderStreakSVG(arena, streak_stats, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .animate = cli.animate,
            .show_sparkline = cli.show_sparkline,
        });
    } else if (std.mem.eql(u8, card_id, "stats")) {
        const dev_stats = try client_ptr.getOverallStats(username, auth_token, cli.timeframe);
        return try stats_renderer.renderStatsSVG(arena, dev_stats, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    } else if (std.mem.eql(u8, card_id, "rhythm")) {
        const commit_rhythm = try client_ptr.getCommitRhythm(username, auth_token, cli.tz_offset_hours);
        return try rhythm_renderer.renderRhythmSVG(arena, commit_rhythm, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .tz_offset_hours = cli.tz_offset_hours,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    } else if (std.mem.eql(u8, card_id, "radar")) {
        const dna_data = try client_ptr.getDeveloperDNA(username, auth_token, excluded_repos, cli.hide);
        return try radar_renderer.renderRadarSVG(arena, dna_data, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    } else if (std.mem.eql(u8, card_id, "velocity")) {
        const vel_data = try client_ptr.getVelocityStats(username, auth_token);
        return try velocity_renderer.renderVelocitySVG(arena, vel_data, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    } else if (std.mem.eql(u8, card_id, "milestones") or std.mem.eql(u8, card_id, "trophies") or std.mem.eql(u8, card_id, "achievements")) {
        const milestones_overview = try client_ptr.getMilestones(username, auth_token);
        return try milestones_renderer.renderMilestonesSVG(arena, milestones_overview, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    } else {
        // Default: languages
        const user_langs = try client_ptr.getUserLanguages(username, auth_token, excluded_repos);
        const filtered_stats = try withoutHidden(arena, user_langs, cli.hide);
        return try svg_renderer.renderSVG(arena, &filtered_stats, .{
            .theme = active_theme,
            .card_width = slot_w,
            .card_height = slot_h,
            .langs_count = cli.langs_count,
            .columns = cli.columns,
            .layout = cli.layout,
            .border_radius = cli.border_radius,
            .hide_border = true,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        });
    }
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const cwd = std.Io.Dir.cwd();

    const args = try init.minimal.args.toSlice(arena);
    const cli = parseCliArgs(args);

    // Resolve .env map if present
    const env_map_opt = parseDotEnv(arena, io, cwd);

    // Resolve Auth Token: flag > env > .env
    var auth_token: []const u8 = "";
    if (cli.token) |t| {
        auth_token = github_client.cleanToken(t);
    }
    if (auth_token.len == 0) {
        if (init.environ_map.get("GH_TOKEN")) |t| {
            auth_token = github_client.cleanToken(t);
        }
    }
    if (auth_token.len == 0) {
        if (init.environ_map.get("GITHUB_TOKEN")) |t| {
            auth_token = github_client.cleanToken(t);
        }
    }
    if (auth_token.len == 0) {
        if (env_map_opt) |map| {
            if (map.get("GH_TOKEN")) |t| {
                auth_token = github_client.cleanToken(t);
            } else if (map.get("GITHUB_TOKEN")) |t| {
                auth_token = github_client.cleanToken(t);
            }
        }
    }

    // Resolve Username: flag > env GITHUB_REPOSITORY_OWNER > default
    var username: []const u8 = "adityapandeydev";
    if (cli.username) |u| {
        const trimmed = std.mem.trim(u8, u, " \t\r\n");
        if (trimmed.len > 0) username = trimmed;
    } else if (init.environ_map.get("GITHUB_REPOSITORY_OWNER")) |u| {
        const trimmed = std.mem.trim(u8, u, " \t\r\n");
        if (trimmed.len > 0) username = trimmed;
    }

    // Excluded Repos
    var excluded_repos: std.ArrayList([]const u8) = .empty;
    defer excluded_repos.deinit(arena);
    if (cli.exclude_repo) |ex_str| {
        var iter = std.mem.splitScalar(u8, ex_str, ',');
        while (iter.next()) |item| {
            const clean = std.mem.trim(u8, item, " \t\r\n");
            if (clean.len > 0) {
                try excluded_repos.append(arena, clean);
            }
        }
    }

    std.debug.print("Fetching GitHub stats for user '{s}'...\n", .{username});
    if (auth_token.len > 0) {
        const masked = try github_client.maskToken(arena, auth_token);
        std.debug.print("Authenticated using token: {s}\n", .{masked});
    } else {
        std.debug.print("Running in unauthenticated mode (public repos only)\n", .{});
    }

    var client = github_client.Client.init(arena, io, auth_token);
    client.strict_data = cli.strict_data;

    // Apply theme
    const base_theme = themes.getTheme(cli.theme);
    const active_theme = themes.applyThemeOverrides(
        base_theme,
        cli.bg_color,
        cli.title_color,
        cli.text_color,
        cli.border_color,
        null,
        cli.border_radius,
    );

    // Check if generating Bento Grid
    if (cli.bento or std.mem.eql(u8, cli.card, "bento") or std.mem.eql(u8, cli.card, "grid")) {
        std.debug.print("Composing Universal Bento Grid for user '{s}'...\n", .{username});

        var card_list: std.ArrayList([]const u8) = .empty;
        defer card_list.deinit(arena);

        if (cli.cards.len > 0) {
            if (std.mem.eql(u8, cli.cards, "all")) {
                const all_cards = [_][]const u8{ "milestones", "streak", "stats", "languages", "rhythm", "radar", "velocity" };
                for (all_cards) |c| try card_list.append(arena, c);
            } else {
                var iter = std.mem.splitScalar(u8, cli.cards, ',');
                while (iter.next()) |item| {
                    const clean = std.mem.trim(u8, item, " \t\r\n");
                    if (clean.len > 0) try card_list.append(arena, clean);
                }
            }
        }

        // Defaults if no cards specified
        if (card_list.items.len == 0) {
            const default_cards = [_][]const u8{ "streak", "stats", "languages" };
            for (default_cards) |c| try card_list.append(arena, c);
        }

        const canvas_w: f64 = if (cli.card_width != 400)
            @floatFromInt(cli.card_width)
        else if (std.mem.eql(u8, cli.bento_layout, "mobile") or std.mem.eql(u8, cli.bento_layout, "mobile-stack"))
            420.0
        else
            864.0;
        var layout = try bento_renderer.computeBentoLayout(arena, card_list.items, cli.bento_layout, canvas_w, null, null, cli.langs_count);
        defer layout.deinit();

        std.debug.print("Bento Topology: {d} slots, template '{s}', canvas {d:.1}x{d:.1} px\n", .{
            layout.slots.len, cli.bento_layout, layout.canvas_w, layout.canvas_h,
        });

        var rendered_cards = try arena.alloc([]const u8, layout.slots.len);
        for (layout.slots, 0..) |slot, idx| {
            std.debug.print("  Rendering Slot {d}: {s} ({s}) [{d:.1}x{d:.1} px]...\n", .{
                idx + 1, slot.card_id, @tagName(slot.aspect), slot.w, slot.h,
            });
            rendered_cards[idx] = try renderCardById(
                arena,
                &client,
                username,
                auth_token,
                slot.card_id,
                @as(u32, @intFromFloat(slot.w)),
                @as(u32, @intFromFloat(slot.h)),
                active_theme,
                cli,
                excluded_repos.items,
            );
        }

        const svg_content = try bento_renderer.composeBentoSVG(
            arena,
            &layout,
            rendered_cards,
            active_theme,
            cli.border_radius,
            cli.hide_border,
        );

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "bento.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated Bento Grid '{s}' for '{s}' ({d:.1}x{d:.1} px, {d} cards)\n", .{
            out_file, username, layout.canvas_w, layout.canvas_h, layout.slots.len,
        });
        return;
    }

    if (sculpt.Style.parse(cli.style)) |style| {
        const svg_content = renderSculpted(arena, &client, username, auth_token, cli, .{
            .theme = active_theme,
            .style = style,
            .size = sculpt.Size.parse(cli.size),
            .border_radius = cli.corner orelse 14,
            .hide_border = cli.hide_border,
            .animate = cli.animate,
        }, excluded_repos.items) catch |err| {
            std.debug.print("❌ Error generating the {s} card: {}\n", .{ cli.card, err });
            return err;
        };
        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) try std.fmt.allocPrint(arena, "{s}.svg", .{cli.card}) else cli.output;
        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) cwd.createDirPath(io, dir) catch {};
        }
        try cwd.writeFile(io, .{ .sub_path = out_file, .data = svg_content });
        std.debug.print("✅ Generated the {s} {s} card '{s}' for '{s}'\n", .{ cli.style, cli.card, out_file, username });
        return;
    } else if (!std.mem.eql(u8, cli.style, "classic")) {
        std.debug.print("❌ Unknown style '{s}'. Use 3d, 2d or classic.\n", .{cli.style});
        return error.UnknownStyle;
    }

    // Check if generating streak card
    if (std.mem.eql(u8, cli.card, "streak")) {
        std.debug.print("Fetching GitHub streak data for user '{s}'...\n", .{username});
        const streak_stats = client.getStreakStats(username, auth_token) catch |err| {
            std.debug.print("❌ Error fetching streak stats: {}\n", .{err});
            return err;
        };

        std.debug.print("Current Streak: {d} days ({s} - {s})\n", .{
            streak_stats.current_streak,
            streak_stats.current_streak_start,
            streak_stats.current_streak_end,
        });
        std.debug.print("Longest Streak: {d} days ({s} - {s})\n", .{
            streak_stats.longest_streak,
            streak_stats.longest_streak_start,
            streak_stats.longest_streak_end,
        });
        std.debug.print("Total Contributions: {d} ({s} - {s})\n", .{
            streak_stats.total_contributions,
            streak_stats.first_contribution_date,
            streak_stats.latest_contribution_date,
        });

        const streak_opts = streak_renderer.StreakRenderOptions{
            .theme = active_theme,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .animate = cli.animate,
            .show_sparkline = cli.show_sparkline,
            .mode = cli.layout,
        };

        const svg_content = try streak_renderer.renderStreakSVG(arena, streak_stats, streak_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "streak.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated streak card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            streak_opts.card_width,
            streak_opts.card_height,
        });
        return;
    }

    // Check if generating developer stats card
    if (std.mem.eql(u8, cli.card, "stats")) {
        std.debug.print("Fetching GitHub developer stats ({s}) for user '{s}'...\n", .{ cli.timeframe, username });
        const overall_stats = client.getOverallStats(username, auth_token, cli.timeframe) catch |err| {
            std.debug.print("❌ Error fetching developer stats: {}\n", .{err});
            return err;
        };

        const rating = overall_stats.rating;
        std.debug.print("Developer Rating: {s} ({d}/1000) - {s} [{s}]\n", .{
            rating.tier,
            rating.score,
            rating.title,
            rating.percentile,
        });
        std.debug.print("Commits: {d} | Merged PRs: {d}/{d} | Stars: {d} | Repos: {d}\n", .{
            overall_stats.total_commits,
            overall_stats.merged_prs,
            overall_stats.total_prs,
            overall_stats.total_stars,
            overall_stats.contributed_repos,
        });

        const stats_opts = stats_renderer.StatsRenderOptions{
            .theme = active_theme,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        };

        const svg_content = try stats_renderer.renderStatsSVG(arena, overall_stats, stats_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "stats.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated developer stats card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            stats_opts.card_width,
            stats_opts.card_height,
        });
        return;
    }

    // Check if generating commit rhythm card
    if (std.mem.eql(u8, cli.card, "rhythm")) {
        std.debug.print("Fetching GitHub commit rhythm data for user '{s}' (UTC{s}{d:.1}h)...\n", .{
            username,
            if (cli.tz_offset_hours >= 0) "+" else "",
            cli.tz_offset_hours,
        });
        const rhythm_stats = client.getCommitRhythm(username, auth_token, cli.tz_offset_hours) catch |err| {
            std.debug.print("❌ Error fetching commit rhythm: {}\n", .{err});
            return err;
        };

        std.debug.print("Persona: {s}\n", .{rhythm_stats.persona_title});
        std.debug.print("Peak Window: {s} | Peak Commits: {d}\n", .{ rhythm_stats.peak_window_str, rhythm_stats.peak_count });
        std.debug.print("Commits: {d} total ({d} day / {d} night / {d} weekend)\n", .{
            rhythm_stats.total_commits,
            rhythm_stats.day_commits,
            rhythm_stats.night_commits,
            rhythm_stats.weekend_commits,
        });

        const rhythm_opts = rhythm_renderer.RhythmRenderOptions{
            .theme = active_theme,
            .tz_offset_hours = cli.tz_offset_hours,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        };

        const svg_content = try rhythm_renderer.renderRhythmSVG(arena, rhythm_stats, rhythm_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "rhythm.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated commit rhythm card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            rhythm_opts.card_width,
            rhythm_opts.card_height,
        });
        return;
    }

    // Check if generating developer DNA radar card
    if (std.mem.eql(u8, cli.card, "radar")) {
        std.debug.print("Fetching GitHub developer DNA for user '{s}'...\n", .{username});
        const dna = client.getDeveloperDNA(username, auth_token, excluded_repos.items, cli.hide) catch |err| {
            std.debug.print("❌ Error fetching developer DNA: {}\n", .{err});
            return err;
        };

        std.debug.print("Archetype: {s} ({s})\n", .{ dna.archetype, dna.top_domain_name });
        std.debug.print("Domains: Systems {d:.1}% | Backend {d:.1}% | Frontend {d:.1}% | DevOps {d:.1}% | Data {d:.1}%\n", .{
            dna.systems_pct,
            dna.backend_pct,
            dna.frontend_pct,
            dna.devops_pct,
            dna.data_pct,
        });

        const radar_opts = radar_renderer.RadarRenderOptions{
            .theme = active_theme,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        };

        const svg_content = try radar_renderer.renderRadarSVG(arena, dna, radar_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "radar.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated developer DNA radar card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            radar_opts.card_width,
            radar_opts.card_height,
        });
        return;
    }

    // Check if generating PR velocity & impact card
    if (std.mem.eql(u8, cli.card, "velocity")) {
        std.debug.print("Fetching GitHub PR velocity & impact stats for user '{s}'...\n", .{username});
        const vel_stats = client.getVelocityStats(username, auth_token) catch |err| {
            std.debug.print("❌ Error fetching velocity stats: {}\n", .{err});
            return err;
        };

        std.debug.print("Velocity: {s} ({d}/100) - {s} [Turnaround: {s}, Merge Rate: {d:.1}%]\n", .{
            vel_stats.tier.name,
            vel_stats.velocity_score,
            vel_stats.tier.percentile,
            vel_stats.turnaround_str,
            vel_stats.merge_rate,
        });

        const vel_opts = velocity_renderer.VelocityRenderOptions{
            .theme = active_theme,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        };

        const svg_content = try velocity_renderer.renderVelocitySVG(arena, vel_stats, vel_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "velocity.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated PR velocity & impact card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            vel_opts.card_width,
            vel_opts.card_height,
        });
        return;
    }

    // Check if generating career milestones & achievements card
    if (std.mem.eql(u8, cli.card, "milestones") or std.mem.eql(u8, cli.card, "trophies") or std.mem.eql(u8, cli.card, "achievements")) {
        std.debug.print("Fetching GitHub milestones and achievement trophies for user '{s}'...\n", .{username});
        const milestones_overview = client.getMilestones(username, auth_token) catch |err| {
            std.debug.print("❌ Error fetching milestones: {}\n", .{err});
            return err;
        };

        std.debug.print("Milestones: {s} {s} ({d}/30 pts, {d}/{d} unlocked)\n", .{
            milestones_overview.master_icon,
            milestones_overview.master_title,
            milestones_overview.master_score,
            milestones_overview.unlocked_count,
            milestones_overview.total_count,
        });

        const mil_opts = milestones_renderer.MilestonesRenderOptions{
            .theme = active_theme,
            .card_width = if (cli.card_width != 400) cli.card_width else 424,
            .card_height = if (cli.card_height > 0) cli.card_height else 180,
            .border_radius = cli.border_radius,
            .hide_border = cli.hide_border,
            .hide_title = cli.hide_title,
            .animate = cli.animate,
        };

        const svg_content = try milestones_renderer.renderMilestonesSVG(arena, milestones_overview, mil_opts);

        const out_file = if (std.mem.eql(u8, cli.output, "languages.svg")) "milestones.svg" else cli.output;

        if (std.fs.path.dirname(out_file)) |dir| {
            if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
                cwd.createDirPath(io, dir) catch {};
            }
        }

        try cwd.writeFile(io, .{ .sub_path = out_file, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

        std.debug.print("✅ Successfully generated career milestones card '{s}' for '{s}' ({d}x{d} px)\n", .{
            out_file,
            username,
            mil_opts.card_width,
            mil_opts.card_height,
        });
        return;
    }

    const stats = client.getUserLanguages(username, auth_token, excluded_repos.items) catch |err| {
        std.debug.print("❌ Error fetching stats: {}\n", .{err});
        return err;
    };

    // Parse hidden languages lookup set
    var hidden_map = std.StringHashMap(void).init(arena);
    if (cli.hide) |hide_str| {
        var iter = std.mem.splitScalar(u8, hide_str, ',');
        while (iter.next()) |item| {
            var buf: [128]u8 = undefined;
            const len = @min(item.len, buf.len);
            for (item[0..len], 0..) |c, idx| {
                buf[idx] = std.ascii.toLower(c);
            }
            const clean = std.mem.trim(u8, buf[0..len], " \t\r\n");
            if (clean.len > 0) {
                const duped = try arena.dupe(u8, clean);
                try hidden_map.put(duped, {});
                if (std.mem.eql(u8, clean, "jyputer notebook") or std.mem.eql(u8, clean, "jupyter notebook")) {
                    try hidden_map.put("jupyter notebook", {});
                    try hidden_map.put("jyputer notebook", {});
                }
            }
        }
    }

    // Filter visible languages
    var visible_langs: std.ArrayList(models.LanguageStat) = .empty;
    defer visible_langs.deinit(arena);

    for (stats.languages) |l| {
        var buf: [128]u8 = undefined;
        const len = @min(l.name.len, buf.len);
        for (l.name[0..len], 0..) |c, idx| {
            buf[idx] = std.ascii.toLower(c);
        }
        const lower_name = buf[0..len];

        if (!hidden_map.contains(lower_name)) {
            try visible_langs.append(arena, l);
        }
    }

    var filtered_stats = models.UserStats{
        .username = stats.username,
        .total_bytes = stats.total_bytes,
        .languages = visible_langs.items,
    };

    const render_opts = svg_renderer.RenderOptions{
        .theme = active_theme,
        .card_width = cli.card_width,
        .card_height = cli.card_height,
        .langs_count = cli.langs_count,
        .columns = cli.columns,
        .layout = cli.layout,
        .hide_title = cli.hide_title,
        .custom_title = cli.title,
        .animate = cli.animate,
        .border_radius = cli.border_radius,
        .hide_border = cli.hide_border,
        .show_percent = true,
    };

    const svg_content = try svg_renderer.renderSVG(arena, &filtered_stats, render_opts);

    // If output path includes directory, ensure it exists
    if (std.fs.path.dirname(cli.output)) |dir| {
        if (dir.len > 0 and !std.mem.eql(u8, dir, ".")) {
            cwd.createDirPath(io, dir) catch {};
        }
    }

    try cwd.writeFile(io, .{ .sub_path = cli.output, .data = if (cli.svg_icons) try git_stats.icons.replace(arena, svg_content, active_theme.title_color) else svg_content });

    const display_count = @min(visible_langs.items.len, cli.langs_count);
    std.debug.print("✅ Successfully generated '{s}' for '{s}' ({d} languages)\n", .{
        cli.output,
        username,
        display_count,
    });
}
