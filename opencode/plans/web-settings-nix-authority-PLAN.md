# Web Settings — Nix Authority — Run Document

> **Status:** IN PROGRESS — patch built + endpoint smoke-tested; deploy + browser verification pending.
> **Owner:** John88
> **Date:** 2027-01-02
> **Host:** LINDA
> **Related:** `machines/LINDA/web-settings.nix` (generated), `machines/LINDA/capture-web-settings.py`
> **Upstream patch home:** `LLM-CORE/patches/opencode-web-settings.patch` (pinned opencode-v2 rev `8fbc3de`)

---

## 1. Objective

Make **Nix the authoritative source of truth** for the opencode web-UI
settings that matter for day-to-day stability — **theme, colour scheme,
notification sounds, notification toggles, and the inbox/tab layout**.

The values must survive:

- LibreWolf profile resets / a fresh browser profile,
- nixos-rebuild / redeploy of LINDA,
- switching browsers.

Runtime UI edits become **ephemeral** (session-only). To change a value
permanently: change it in the browser, re-capture, review the diff,
`nixos-rebuild switch`. A UI change requires a Nix update to persist.

---

## 2. Background — why this exists

Investigated 2027-01-01/02 on LINDA:

1. **Where the web-UI settings live.** The V2 web app persists its settings in
   **browser localStorage**, not server config:
   `~/.config/librewolf/librewolf/<profile>/storage/default/http+++127.0.0.1+4108/ls/data.sqlite`
   (Snappy-compressed values). Keys observed:
   - `settings.v3` — the full app settings document
   - `opencode-theme-id`, `opencode-color-scheme`,
     `opencode-theme-css-{dark,light}` (derived CSS caches)
   - `opencode.global.dat:*`, `opencode.window.*` — navigation/tab state

2. **Source verification.** The working tree at `/speed-storage/repo/opencode`
   was at **v2.0.8** (`7673ed6`); the deployed rev is **2.4.5+8fbc3de**
   (`8fbc3def19ed4d20bd040efbb768ea5721e45b5d`, present in the git object DB).
   Source was inspected via `git show 8fbc3de:…`:
   - `packages/app/src/settings/model.tsx:442` — `persisted({ key: "settings.v3", sync: true }, settingsPersistence, defaultSettings)`;
   - `packages/app/src/runtime/persistence/storage.ts:556` — host storage is
     gated on `platform.platform === "desktop"`; web falls back to
     `localStorageView`;
   - `packages/ui/src/theme/context.tsx:30-35` — theme keys; `machine.ts:103`
     colour scheme literals `light|dark|system`;
   - `packages/cli/src/services/web-ui.ts` — the CLI web-UI handler that
     separates `/api/*` (API router) from static assets; the natural seam
     for a read-only endpoint;
   - `packages/server/src/` has **no settings handler**; `kv` table exists
     (`packages/core/src/kv.ts`) but is not exposed as a settings store;
   - `defaultSettings` is hardcoded (`model.tsx:358`); `cli.json` is not read
     for `settings.v3`.

3. **Separate bug already diagnosed:** `/etc/opencode2-global/cli.json`
   (V2 CLI config: `theme`, `session.*`, `animations`, `diffs`) is a
   Nix-owned tmpfiles `L+` symlink; UI writes replace it at runtime and the
   next switch reverts it. That file is already Nix-managed via
   `services.opencode-fleet.cli.settings` in `machines/LINDA/default.nix`
   (theme vercel, diffs wrap word, session sidebar auto, scrollbar false,
   thinking show, animations true). It is **not** the subject of this plan
   except as a parallel surface.

4. **Rejected alternatives:**
   - LDAP / auth login — authentication does not persist client settings.
   - Server-side per-user namespace storage (the earlier design) — would
     make settings browser-independent but still runtime-writable, not
     Nix-authoritative.
   - Desktop host storage — web-only; a different client surface.

---

## 3. Decisions

| # | Decision | Rationale |
|---|---|---|
| D1 | **Nix is authoritative.** No runtime writes persist. | User requirement: "require a nix update to persist". |
| D2 | **Mechanism = read-only endpoint + boot-time overlay.** `GET /api/web-settings` served by the CLI web-UI handler; the app fetches it at boot and overlays declared fields above built-in defaults; UI edits stay in-memory per session. | Minimal patch; no protocol/HttpApi group, no client codegen; no storage/sync machinery. |
| D3 | **No server-side namespace storage.** | Nothing to reconcile with one writer. |
| D4 | **Document shape:** `{ theme.id, colorScheme, appearance.tabLayout, notifications.*, sounds.* }` — the important components. | Explicit user scope; activity state (tabs, pins, `lastUsed`, history) excluded. |
| D5 | **Endpoint is public** under `no-server-auth.patch` + loopback-only (LINDA). If auth is re-enabled, the route must sit behind the same gate. | Matches the existing `no-server-auth` deployment model. |
| D6 | **Capture is script-generated.** `capture-web-settings.py` decodes the browser localStorage to `web-settings.nix`; Nix assertions reject invalid values at eval. | Reliable capture of the values the UI actually holds; no hand-transcription. |
| D7 | **Patch lives in `LLM-CORE/patches/`** as a new patch beside the five existing, applied via `opencodeV2NoAuth` `overrideAttrs`. | Existing patch pipeline; pinned to `8fbc3de`. |

### Interpretation parked for confirmation

"inbox notification mode" was read as **`appearance.tabLayout = "inbox"`**
(the experimental inbox layout) together with the **`notifications.*`**
toggles and **`sounds.*`**. Confirm or correct when work resumes.

---

## 4. Completed so far (all uncommitted, working tree)

| File | State | Contents |
|---|---|---|
| `machines/LINDA/capture-web-settings.py` | new | Reads a copy of the LibreWolf `ls/data.sqlite`, decodes Snappy values, writes `web-settings.nix`. Reads `settings.v3`, `opencode-theme-id`, `opencode-color-scheme`. |
| `machines/LINDA/web-settings.nix` | new, generated | Captured values with Nix assertions. |
| `opencode/plans/web-settings-nix-authority-PLAN.md` | new | This document. |

### Captured values (2027-01-02 snapshot)

```
theme.id          = "vercel"
colorScheme       = "dark"
appearance.tabLayout = "inbox"
notifications     = { agent=true; permissions=true; questions=true; errors=true; }
sounds            = { agentEnabled=true; agent="yup-03";
                      permissionsEnabled=true; permissions="nope-03";
                      questionsEnabled=true; questions="staplebops-05";
                      errorsEnabled=true; errors="nope-03";
                      interfaceEnabled=true; }
```

Notes from capture:

- `notifications.agent` changed `false` → `true` between the 00:06 and 02:02
  snapshots — the user was still editing; re-capture immediately before
  deployment.
- `general.newTimeline = true` was present but is **out of scope** (not one
  of the named components).
- The theme CSS caches (`opencode-theme-css-*`) are derived from the theme id
  and are **not** encoded.

### Verification done

- `nix-instantiate --eval --strict --json machines/LINDA/web-settings.nix` —
  passes, returns the document.
- Negative tests: a bogus sound id (`bogus-99x`) and an invalid
  `tabLayout` (`sidebar`) each fail evaluation with the assertion message.
- Allowed-value sets checked against opencode `8fbc3de`:
  - sounds — `packages/app/src/shell/notifications/sound.ts`
    (`alert|bip-bop|nope|staplebops|yup`-`NN`)
  - `colorScheme` — `packages/ui/src/theme/machine.ts` (`light|dark|system`)
  - `tabLayout` — `packages/app/src/settings/model.tsx`
    (`horizontal|vertical|inbox`)
  - `theme id` — only confirmed that `vercel` exists at `8fbc3de`
    (`packages/ui/src/theme/themes/vercel.json`); **not** validated against
    the full built-in theme list.

### Running the capture script on LINDA

Python is not on LINDA's PATH:

```bash
cd machines/LINDA
nix shell nixpkgs#python3 -c python3 capture-web-settings.py
```

---

## 4a. Implementation applied (2027-01-02)

The following is now in the working trees (uncommitted):

**LLM-CORE**

- `patches/opencode-web-settings.patch` — new, applies cleanly to
  `8fbc3def19ed4d20bd040efbb768ea5721e45b5d` (`git apply --check`):
  - `packages/cli/src/services/web-ui.ts`: `GET`/`HEAD /api/web-settings`
    serves `OPENCODE_WEB_SETTINGS_FILE` (default
    `/etc/opencode2/web-settings.json`), `Content-Type: application/json`,
    `Cache-Control: no-store`, `404` when absent, `405` otherwise. Served
    before API auth like the web shell. No protocol/client-codegen change.
  - `packages/app/src/settings/model.tsx`: web platform fetches the document
    at settings init; recursive merge of plain objects (arrays/primitives
    replace) over `unwrap(store)`; merged result validated with
    `Persistence.withInitial(settingsPersistence, defaultSettings)`;
    `setStore(reconcile(...))`; `theme.id` → `theme.setTheme`,
    `colorScheme` → `theme.setColorScheme`; `ready` = persisted ready AND
    fetch settled.
- `flake.nix` — patch added to `opencodeV2NoAuth` patch list + comment block.
- `nix/modules/opencode-fleet.nix`:
  - new option `services.opencode-fleet.webSettings` (attrs, default `{}`);
  - `webSettingsFile = pkgs.writeText "web-settings.json" (toJSON cfg.webSettings)`;
  - tmpfiles rule `L+ /etc/opencode2/web-settings.json - - - - <file>` when
    `cfg.webSettings != {}`.

**NixOS-Configuration**

- `machines/LINDA/capture-web-settings.py` — document shape updated:
  `{ theme.id, colorScheme, settings = { appearance, notifications, sounds } }`;
  assertions moved under `doc.settings.*` + `theme.id` non-empty string check.
- `machines/LINDA/web-settings.nix` — regenerated in the new shape.
- `machines/LINDA/default.nix` — `webSettings = import ./web-settings.nix;`
  inside `services.opencode-fleet`.

**Verification so far**

- Patch applies to clean `8fbc3de` (`git apply --check` OK).
- `nix-instantiate --parse` OK on `flake.nix` and
  `nix/modules/opencode-fleet.nix`.
- LINDA eval with `--override-input LLM-CORE git+file:///…/LLM-CORE`:
  - tmpfiles rule present:
    `L+ /etc/opencode2/web-settings.json - - - - /nix/store/00y678rfijga0x7hmbkp27kj0ndc2lrj-web-settings.json`
  - `config.services.opencode-fleet.webSettings` evaluates to the document
    (theme vercel, colorScheme dark, tabLayout inbox, sound yup-03).
- `nix build .#opencode-v2` (LLM-CORE) — **PASSED**:
  `/nix/store/xjhbm6ifmx85nv74x8m0zkjh0v9jg8xp-opencode-2.4.5+8fbc3de`
  (patch applied, bun build compiled server + app bundle).
- Endpoint smoke test against the built binary (`serve --hostname 127.0.0.1
  --port 4109`, throwaway `OPENCODE_*` dirs + `OPENCODE_WEB_SETTINGS_FILE`):
  - absent file → `404`; present file → `200`, `content-type:
    application/json`, `cache-control: no-store`, body identical; `HEAD` →
    `200`; `POST` → `405`; existing `/api/session` → `200` unaffected.
- Typecheck / client codegen NOT run (no bun/node_modules in this
  environment); the patch adds no protocol group so no codegen is expected.
- App-side overlay (`settings/model.tsx`) compiled into the bundle but not
  runtime-tested in a browser yet.
- Not deployed; deployment + fresh-profile verification (§5.3) still pending.

---

## 5. Remaining work

### 5.1 LLM-CORE patch — `patches/opencode-web-settings.patch`

Against `8fbc3def19ed4d20bd040efbb768ea5721e45b5d`.

1. `packages/cli/src/services/web-ui.ts`:
   - intercept `GET`/`HEAD /api/web-settings` before the `/api/*` API
     pass-through;
   - read `OPENCODE_WEB_SETTINGS_FILE` (default
     `/etc/opencode2/web-settings.json`) via the handler's existing
     `FileSystem` service;
   - `200` `application/json` `cache-control: no-store` when present;
     `404` when absent; `405` for non-GET/HEAD.
   - No protocol/HttpApi group → no client codegen.
2. `packages/app/src/settings/model.tsx` (and the theme layer as needed):
   - fetch `/api/web-settings` at settings init; decode against
     `settingsPersistence`; overlay as the **authoritative layer** above
     defaults and stored values (Nix-declared fields win);
   - the overlay must be a **derived layer**, not a one-time store write
     (a plain `setStore` is overwritten by the next setter and re-persisted);
   - **gate `ready`** on the fetch so `persisted`'s synchronous
     localStorage hydration does not flash or `sync: true`-broadcast stored
     values before the authoritative values land;
   - apply `colorScheme` to the theme layer (`opencode-color-scheme`);
     theme id in `theme.id` must reconcile with `cli.settings.theme.name`
     (both `vercel`);
   - undefined merge semantics: pick replace-per-top-level-group or
     deep-merge leaves, and test it (arrays replace, per
     `Persistence.array`).
3. Register the patch in `LLM-CORE/flake.nix` (`opencodeV2NoAuth`,
   `patches = (old.patches or [ ]) ++ [ … ]`) and in the patch-list comment.
4. Header prose in the patch file: intent, scope, loopback/auth caveat,
   applies-to rev — mirror `opencode-state-paths-v2.patch` /
   `no-server-auth.patch` style.
5. Maintenance: the patch is tied to `8fbc3de`; re-verify on every
   `opencode-v2` bump (the repo's other patches already carry
   rev-specific notes).

### 5.2 Nix wiring

1. LLM-CORE module option **`services.opencode-fleet.webSettings`** (attrset)
   that writes `/etc/opencode2/web-settings.json` via tmpfiles `L+` (the
   `cli.json` pattern). Recommended over a LINDA-only tmpfiles rule so the
   DNA lives in LLM-CORE next to `cli.settings`.
2. `machines/LINDA/default.nix`: set `webSettings = import ./web-settings.nix;`
   inside the `services.opencode-fleet` block (LINDA only for now).
3. `git add -N machines/LINDA/web-settings.nix` (flakes only see tracked
   files).
4. Wire/verify the tmpfiles rule ordering relative to
   `/etc/opencode2-global` (`d` rule).

### 5.3 Verification

1. `git worktree add /tmp/opencode2/oc-8fbc3de 8fbc3de`; apply the patch;
   `git apply --check`.
2. `nix build .#opencode-v2` in LLM-CORE (patch applies + bun build compiles
   server and app).
3. Deploy LINDA; `curl -s http://127.0.0.1:4108/api/web-settings` returns
   the Nix JSON; `404` when the file is absent.
4. Fresh LibreWolf profile / cleared site data: UI renders theme `vercel`,
   dark scheme, inbox tab layout, notification toggles and sound choices from
   Nix.
5. Change a setting in the UI → reload → Nix value returns.
6. Change a value in `web-settings.nix` → rebuild → reload → new value
   appears.
7. Regression: existing `/api/*` routes and static assets unaffected;
   `cli.json` behaviour unchanged.

### 5.4 Review items from the design review (must be settled in the patch)

- Overlay as derived layer; `ready` gating.
- Schema validation of the document (decode with `settingsPersistence`;
  drop invalid fields or fail loudly — decide).
- Merge semantics documented and tested.
- Desktop parity: patch is web-only; `opencode2-desktop` uses host-side
  namespace storage and does not read `/api/web-settings` — document this
  limitation (or extend later).
- Route auth: public on loopback under `no-server-auth`; note in patch
  header.

---

## 6. Working-tree notes (important)

The repository currently contains **unrelated in-flight changes** that must
not be folded into this task:

- staged: `documentation/folddown-and-transit.md`, `environments/code.nix`,
  `environments/i3wm_darthpjb.nix`, `flake.lock` (opencode-v2 pin
  `02b2f38`);
- unstaged: `machines/LINDA/default.nix` (anthropic provider), `secrets/LINDA-openCODE-token`;
- branch `folddown/decommission`, ahead of `origin/folddown/decommission`
  by 2 commits (`16f98ee`, `1cb07d6` — opencode-v2 pin update).

Files added by this task:

- `machines/LINDA/capture-web-settings.py`
- `machines/LINDA/web-settings.nix`
- `opencode/plans/web-settings-nix-authority-PLAN.md`
