# Using Bolt — guide for the client's team

Open the **Bolt Console** tile. The screen has two sides:

- **Left — the process**, three tabs in the order you work: **1 Smart Forms → 2 Drafts → 3 Migrations**.
- **Right — Setup and Help.** The *Setup* card shows whether everything is ready (SAP system,
  GitHub connection, target repository, AI provider, driver index, administrators) and the
  **LIVE** pill when Bolt can send to GitHub. *Open setup* opens the Setup page (administrators).
  *Open help* opens the full in-app help (searchable) — it always describes the installed version.

The same help is in the app: `app/bolt-fiori/webapp/help/help.html`. Keep the two in step.

## 1. Choose the Smart Forms to migrate — *1 Smart Forms*

- Every custom Smart Form of this system is listed, with package, *Printed by* (driver programs and
  output types), last change and **complexity** (v2.5.0). Filter with the counts (*All, Can be selected,
  In migration, Stopped, Completed*), by complexity, and search.
- **Complexity** — High / Medium / Low, hover for what was counted. A structural first impression of the
  form, worked out from the form itself in this system (same rating as at *Commit*) by the daily job
  `ZABR_BOLT_DRIVER_INDEX` and kept in table `ZABT_BOLT_FCPLX`: the list never exports forms while you
  wait. Only new forms and forms changed since the last run are rated again (STXFADM last change date and
  time). *Not calculated* = a form the job has not seen yet; *changed since - next daily run* = changed
  after the rating. The job's selection *Recalculate all complexity* rates every form again.
- Tick the forms → **Next (n)** → check the list → **Commit**.
- Each form gets the next **serial number** and its own GitHub branch. Its legacy files are produced
  in SAP and sent automatically — the dialog shows the result per form. Nothing has to be
  downloaded or uploaded.
- **GitHub not ready?** (not connected, no repository, no push access) — you can still commit: the
  button reads **Save as drafts** and the forms wait on the *Drafts* tab with their serial numbers.
- A form **in migration** or **completed** cannot be ticked (ticking several shows one summary of
  what was left out). A **stopped** form can: that starts a **re-process run** — new serial number,
  new branch, freshly produced files; the stopped run is closed.
- *Export* saves the list to a spreadsheet.

## 2. Send what has not reached GitHub — *2 Drafts*

- A draft = committed, but its initial load (legacy files + status file) is not on GitHub yet:
  saved while GitHub was not ready, or the send failed (certificate, network, proxy, GitHub
  refused, form locked). *Last attempt* shows the reason and the number of attempts.
- **Send to GitHub** (one row) or **Send all drafts** — repeat as often as needed, there is no
  limit when you send by hand. A sent draft moves to *3 Migrations*.
- **Discard** (bin) — the draft leaves the list and the form can be selected again (kept as stopped
  for the history; nothing was on GitHub).
- The background job `ZABR_BOLT_SYNC` retries drafts every 15 minutes once GitHub is set up, up to
  *Maximum send attempts* (default 5) per draft.

## 3. Follow the migrations — *3 Migrations*

- One row per migration on GitHub: serial number, form, branch, status, who it is waiting on (and
  the engineer window), complexity, last status change and age.
- Filters with counts: **Needs me** (waiting for your action — highlighted), *In progress, Stopped,
  Completed*. *Show replaced runs* adds the runs closed by a re-process.
- The list shows the status saved in SAP (`ZABT_BOLT_MIG`, changes as rows in `ZABT_BOLT_HIST`). It
  is read from GitHub at every open / refresh of the dashboard, every 2 minutes while the page stays
  open (paused while forms are ticked, a dialog is open or the tab is in the background), by the
  background job every 15 minutes, and at once with **Read statuses**. SAP reads one migration at
  most once a minute however many screens refresh (`ZCL_AB_BOLT_CONFIG=>gc_resync_secs`). The
  migration page refreshes every 2 minutes too, never while an answer is being typed or files are
  staged; *Read from GitHub hh:mm* is the time of the last read. *open 3 d* under the
  status date = time since the commit (*took* when completed). *Export* saves the list.

### Migrations started before Bolt — report `ZABR_BOLT_IMPORT` (v2.3.0; any user ID since v2.3.1)

Brings every migration that is on GitHub but not in this system's Bolt into the list: tickets of the
Bolt Console web app, or committed from another SAP system.
- Transaction `ZABBOLTIMPORT` (or `ZABBOLT` → 3; SE38 → `ZABR_BOLT_IMPORT` works as well). Any user ID may run it (no Bolt administrator needed) — e.g. the
  development user that pulls Bolt with abapGit.
- Selection: *Test run* (default on), *Also forms not on this system*, *Initiator: Fiori user ID*
  (default: you — **enter the Fiori user**: it becomes the initiator of every migration whose Queued
  entry names no user of this system, i.e. all web-app tickets, and Bolt e-mails go to the initiator),
  *Branches* (pattern, `*` = all).
- Per branch with the Setup prefix: reads the status file (`<status folder>/*_status.md`), checks the
  file belongs to that branch (its title gives the branch name — copied test branches are skipped), takes
  the form from the legacy-grab snapshot `<branch>/<FORM>.md` (else the title), and saves one
  `ZABT_BOLT_MIG` row, one `ZABT_BOLT_HIST` row per status entry (client headings → client events,
  other headings → engineer) plus *Imported from GitHub*, and one `ZABT_BOLT_FILE` row per file.
- Serial no.: the one Bolt wrote into the Queued entry when free here, else the next free (oldest first).
  Created at = time of the Queued entry; initiator = the user of the Queued entry if that user exists here.
- Complexity: from the Queued entry (Bolt tickets); web-app tickets have none there, so it is calculated
  from the Smart Form in this system (v2.4.1). A migration already in Bolt without complexity gets it on
  the next run (result *Complexity added*) — run the report again once for those imported with v2.3.x.
- Never writes to GitHub; skips migrations already in Bolt (same branch, or same form and run).
  Same serial lock as *Commit*. Afterwards `ZABR_BOLT_SYNC` keeps them current.

## 4. Work on one migration — click a row

- A **draft** shows the reason it is not on GitHub yet with **Send to GitHub** / **Discard draft**.
  Legacy documents and the communication panel appear once it is on GitHub.
- **Migration status** shows the status file the engineer keeps on the branch, newest entry first.
- **Waiting on: client** — do what the note says, then:
  - **I've done this — confirm** (a note is optional). Only this lets the engineer continue.
  - or **Report a problem / Ask a question / Request a change** (type a note or attach files).
- **Raise a concern** — any time, also after completion.
- Files: drag them onto the box or *Choose files*; remove any before sending.
- **Stop this migration** (with a reason) pauses all work; **Resume migration** continues exactly
  where it was. To start over instead, select the form again on the Smart Forms tab.
- **Legacy documents** — add more reference files, or take files off the list (the branch keeps
  them), then **Save changes**.
- **Code check** (v2.4.0; hidden once the system is confirmed as production, v2.5.0) — before you pull and activate, **Check code** runs the ABAP syntax check
  in this system on the branch: the form interface (`src/*.sfpi.xml`: types, parameters, global data,
  initialization, form routines, declared input/output fields) and the driver change
  (`docs/driver_change/*.abap`, checked inside its program; a warning if the program here differs from
  the one the change was made from). Nothing is pulled or changed in SAP. An error is written to the
  status file as a concern and the migration waits on the engineer — do not activate until the check
  passes. It stops at the first error of each object: run it again after each fix.
- **Status history** — every event with date, user and status, kept in SAP.
- **AI summary** — a plain-language summary of the form from its legacy grab.

## 5. Setup (administrators)

*Open setup* on the right. See `04_installation.md` part D. Only users listed under
*Administrators* can change it; everybody can see it.

**System role (v2.5.0).** Bolt runs where the real Smart Forms are — in the end the production system —
while the migration code is pulled and activated in development. Once Bolt has moved to production, an
administrator chooses **Confirm move to production** (asked once more; user and time recorded). Then
*Check code* is switched off on every migration page (activation in development checks the code) and the
start page shows *Production* next to the system; everything else is unchanged. **Switch back to
development / test** undoes it. The panel also shows the SCC4 client role and warns when SCC4 says
production but it is not confirmed yet.

**Required**: GitHub connection, target repository, and once report `ZABR_BOLT_DRIVER_INDEX`. **Optional**:
client name / administrators, AI provider, reference library, Advanced. Each section of the page starts with a
box saying whether it is required, what it is for and what happens without it. The **AI provider is not needed
for migrations** - it only feeds *AI summary* on a migration page; *Built-in (offline)* is enough and counts as
ready (with OpenAI / Anthropic the form's legacy grab is sent to that provider).

**Reset connections** (bottom of the Setup page, administrators): for a fresh start with new
connections. Two confirmations; removes the GitHub token and AI key (`ZABT_BOLT_SECRT`) and puts
every connection and advanced setting back to the installation defaults (`ZABT_BOLT_SETUP`);
optionally also the client name / administrators and the library list (`ZABT_BOLT_LIB`).
Migrations, history, drafts and the driver index are never removed.

**Technical programs — transaction `ZABBOLT` (v2.6.0).** Every technical program of Bolt in one
transaction, for administrators and Basis. **Open technical programs (ZABBOLT)** — in the Setup panel on the
start page and on the Setup page, administrators only — opens it in SAP GUI for HTML in a new browser tab
(same client); in SAP GUI enter `ZABBOLT`. abapGit is deliberately not part of it. The screen describes
every entry; choose one and press Execute (F8):

| # | Entry | Program | When |
|---|---|---|---|
| 1 | `ZABBOLTSYNC` — read statuses, send drafts | `ZABR_BOLT_SYNC` | job `Z_AB_HR_BOLT_SYNC` every 15 minutes |
| 2 | `ZABBOLTDRVIX` — driver index and complexity | `ZABR_BOLT_DRIVER_INDEX` | once after installation, then job `Z_AB_DA_BOLT_DRIVER_INDEX` daily |
| 3 | `ZABBOLTIMPORT` — import migrations from GitHub | `ZABR_BOLT_IMPORT` | on request (chapter 3) |
| 4 | `ZABBOLTTEST` — backend self-test | `ZABR_BOLT_SELFTEST` | after installation / upgrade, or when sending fails |
| 5 | Bolt tables, display only | — | the secrets table is never shown; settings are changed on the Setup page |
| 6–9 | `SM37`, `STVARV`, `SOST`, `STRUST` | — | jobs, switches, e-mails, certificates |

- For 1 and 2 the screen shows the last background run of the past 7 days (finished / *CANCELLED*) and the
  next scheduled one, or *NOT SCHEDULED*. Tick **Schedule as background job** (and *Job runs under user*)
  to create the job from here with the program's default selection — every 15 minutes from now, or daily at
  02:00 from tomorrow. It asks once more and never creates a second job while one is scheduled.
- Without the tick the program's own selection screen opens (F9 there = once in background).
- Every program starts through its own transaction with the authorization check: the role (`S_TCODE`)
  decides who may run what; scheduling under another user needs `S_BTCH_NAM`.

**Vernasoft e-mail addresses** (Setup page, next to Administrators; v2.2.0): the migration team's
addresses, comma separated. See chapter 6.

## 6. E-mail notifications (v2.2.0)

- **Vernasoft update → you.** When the migration team writes a new entry into a status file, the next
  read (a Bolt page opening / refreshing, or job `ZABR_BOLT_SYNC` every 15 minutes) e-mails the user who
  committed the migration and every user who answered on it (from the history). Content: form, status,
  waiting on, what is needed, the new entries. Your own answers do not e-mail you.
- **Your answer → Vernasoft.** Every answer on a migration page (confirm, problem, question, change,
  concern) is e-mailed to the *Vernasoft e-mail addresses* with the text and the attached files
  (up to 10 MB per answer; the files are on GitHub in any case).
- **Prerequisites:** SAPconnect `SCOT` for e-mail; users' e-mail addresses in `SU01`. Check sends in `SOST`.
- **Switch off:** `STVARV` parameter `ZAB_BOLT_NOTIFY_OFF` = `X`. An e-mail problem never blocks saving.
- **How it works:** `ZCL_AB_BOLT_NOTIFY` queues in the action handler (a status change without a client
  event = Vernasoft update; `respond` = client answer) and sends in the saver of the migration BO
  (`with additional save`, save phase). No communication text is stored in SAP.
