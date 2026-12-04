*&---------------------------------------------------------------------*
*& Report ZABR_BOLT_CONSOLE  (transaction ZABBOLT)
*&---------------------------------------------------------------------*
*& Bolt - every technical program and maintenance step of Bolt in one
*& place (v2.6.0). The client's day-to-day work is done in the Bolt Fiori
*& app, which links to this transaction (Setup panel, Setup page).
*&
*&   Scheduled jobs           1 ZABBOLTSYNC   ZABR_BOLT_SYNC
*&                            2 ZABBOLTDRVIX  ZABR_BOLT_DRIVER_INDEX
*&   One-time / on request    3 ZABBOLTIMPORT ZABR_BOLT_IMPORT
*&                            4 ZABBOLTTEST   ZABR_BOLT_SELFTEST
*&   Maintenance and checks   5 Bolt tables (display only), 6 SM37,
*&                            7 STVARV, 8 SOST, 9 STRUST
*&
*& A program is started through its own transaction WITH AUTHORITY-CHECK,
*& so S_TCODE decides who may run what. 1 and 2 can also be scheduled as
*& their periodic jobs from here (Z_AB_HR_BOLT_SYNC every 15 minutes,
*& Z_AB_DA_BOLT_DRIVER_INDEX daily at 02:00); a job that is already
*& scheduled is not created twice. The last and next background run of
*& each program is shown under its description. abapGit is deliberately
*& not part of it. Bolt tables are display only - Bolt keeps them itself,
*& and ZABT_BOLT_SECRT (GitHub token, AI key) is never shown.
*&
*& Selection-screen comment fields may have at most 8 characters, so they
*& are named t_<block><line> (t_11 = block 1, line 1; t_1j = job line).
*&---------------------------------------------------------------------*
REPORT zabr_bolt_console.

*----------------------------------------------------------------------*
* Overview: the order on a new system
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b0 WITH FRAME TITLE t_b0.
SELECTION-SCREEN COMMENT /1(79) t_o1.
SELECTION-SCREEN COMMENT /1(79) t_o2.
SELECTION-SCREEN COMMENT /1(79) t_o3.
SELECTION-SCREEN COMMENT /1(79) t_o4.
SELECTION-SCREEN END OF BLOCK b0.

*----------------------------------------------------------------------*
* The choice: one radio button per entry, grouped
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK br WITH FRAME TITLE t_br.
SELECTION-SCREEN COMMENT /1(70) t_h1.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_sync RADIOBUTTON GROUP prg DEFAULT 'X'.
SELECTION-SCREEN COMMENT 4(75) t_r1 FOR FIELD rb_sync.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_drix RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r2 FOR FIELD rb_drix.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN SKIP.
SELECTION-SCREEN COMMENT /1(70) t_h2.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_impt RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r3 FOR FIELD rb_impt.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_test RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r4 FOR FIELD rb_test.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN SKIP.
SELECTION-SCREEN COMMENT /1(70) t_h3.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_tabl RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r5 FOR FIELD rb_tabl.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_jobs RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r6 FOR FIELD rb_jobs.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_vars RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r7 FOR FIELD rb_vars.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_mail RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r8 FOR FIELD rb_mail.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
PARAMETERS rb_cert RADIOBUTTON GROUP prg.
SELECTION-SCREEN COMMENT 4(75) t_r9 FOR FIELD rb_cert.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN END OF BLOCK br.

*----------------------------------------------------------------------*
* Options: scheduling (1, 2) and the table to display (5)
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK bo WITH FRAME TITLE t_bo.
PARAMETERS cb_job   AS CHECKBOX DEFAULT abap_false.
PARAMETERS p_jobusr TYPE syuname DEFAULT sy-uname.
PARAMETERS p_tab    TYPE tabname AS LISTBOX VISIBLE LENGTH 45 DEFAULT 'ZABT_BOLT_MIG'.
PARAMETERS p_rows   TYPE i DEFAULT 500.
SELECTION-SCREEN END OF BLOCK bo.

*----------------------------------------------------------------------*
* 1  ZABBOLTSYNC - ZABR_BOLT_SYNC - read statuses and send drafts
*    Job Z_AB_HR_BOLT_SYNC every 15 minutes. Reads the status file of every
*    open migration from GitHub into ZABT_BOLT_MIG/HIST and sends drafts
*    (PENDING/FAILED) up to "Maximum send attempts".
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE t_b1.
SELECTION-SCREEN COMMENT /1(79) t_11.
SELECTION-SCREEN COMMENT /1(79) t_12.
SELECTION-SCREEN COMMENT /1(79) t_13.
SELECTION-SCREEN COMMENT /1(79) t_14.
SELECTION-SCREEN COMMENT /1(79) t_1j.
SELECTION-SCREEN END OF BLOCK b1.

*----------------------------------------------------------------------*
* 2  ZABBOLTDRVIX - ZABR_BOLT_DRIVER_INDEX - driver index and complexity
*    Once after installation, then job Z_AB_DA_BOLT_DRIVER_INDEX daily.
*    Writes ZABT_BOLT_DRVIX (driver programs per form) and, since v2.5.0,
*    ZABT_BOLT_FCPLX (complexity of new and changed forms).
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE t_b2.
SELECTION-SCREEN COMMENT /1(79) t_21.
SELECTION-SCREEN COMMENT /1(79) t_22.
SELECTION-SCREEN COMMENT /1(79) t_23.
SELECTION-SCREEN COMMENT /1(79) t_24.
SELECTION-SCREEN COMMENT /1(79) t_25.
SELECTION-SCREEN COMMENT /1(79) t_26.
SELECTION-SCREEN COMMENT /1(79) t_2j.
SELECTION-SCREEN END OF BLOCK b2.

*----------------------------------------------------------------------*
* 3  ZABBOLTIMPORT - ZABR_BOLT_IMPORT - import migrations from GitHub
*    On request. Test run first (default), then a real run. Never writes
*    to GitHub; adds missing complexity to migrations already in Bolt.
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE t_b3.
SELECTION-SCREEN COMMENT /1(79) t_31.
SELECTION-SCREEN COMMENT /1(79) t_32.
SELECTION-SCREEN COMMENT /1(79) t_33.
SELECTION-SCREEN COMMENT /1(79) t_34.
SELECTION-SCREEN COMMENT /1(79) t_35.
SELECTION-SCREEN COMMENT /1(79) t_3j.
SELECTION-SCREEN END OF BLOCK b3.

*----------------------------------------------------------------------*
* 4  ZABBOLTTEST - ZABR_BOLT_SELFTEST - backend self-test
*    On request: after installation, after an upgrade, or when sending to
*    GitHub fails. Exports one form like a Commit; checks GitHub and AI.
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b4 WITH FRAME TITLE t_b4.
SELECTION-SCREEN COMMENT /1(79) t_41.
SELECTION-SCREEN COMMENT /1(79) t_42.
SELECTION-SCREEN COMMENT /1(79) t_43.
SELECTION-SCREEN COMMENT /1(79) t_4j.
SELECTION-SCREEN END OF BLOCK b4.

*----------------------------------------------------------------------*
* 5-9  Maintenance and checks
*    5 displays one Bolt table read only; 6-9 open SM37, STVARV, SOST and
*    STRUST (each WITH AUTHORITY-CHECK).
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b5 WITH FRAME TITLE t_b5.
SELECTION-SCREEN COMMENT /1(79) t_51.
SELECTION-SCREEN COMMENT /1(79) t_52.
SELECTION-SCREEN COMMENT /1(79) t_53.
SELECTION-SCREEN END OF BLOCK b5.


*----------------------------------------------------------------------*
* What the wrapper does for each entry.
*----------------------------------------------------------------------*
CLASS lcl_console DEFINITION FINAL.
  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_table,
        name TYPE tabname,
        text TYPE string,
      END OF ty_table,
      ty_t_table TYPE SORTED TABLE OF ty_table WITH UNIQUE KEY name.

    "! The Bolt tables that may be displayed (never ZABT_BOLT_SECRT).
    CLASS-METHODS bolt_tables
      RETURNING VALUE(rt_tables) TYPE ty_t_table.

    "! Last and next background run of a program (SM37 data, last 7 days).
    CLASS-METHODS status_text
      IMPORTING iv_prog        TYPE progname
                iv_job         TYPE string
      RETURNING VALUE(rv_text) TYPE string.

    "! Starts a transaction with the user's authorization check.
    CLASS-METHODS start_tcode
      IMPORTING iv_tcode TYPE tcode.

    "! Creates the periodic job of a program unless one is scheduled already.
    "! iv_minutes > 0: start now, every iv_minutes; else daily at 02:00 from tomorrow.
    CLASS-METHODS schedule
      IMPORTING iv_prog    TYPE progname
                iv_job     TYPE btcjob
                iv_user    TYPE syuname
                iv_minutes TYPE i.

    "! One Bolt table read only in an ALV (up to iv_rows rows, primary key order).
    CLASS-METHODS show_table
      IMPORTING iv_table TYPE tabname
                iv_rows  TYPE i.
ENDCLASS.


CLASS lcl_console IMPLEMENTATION.

  METHOD bolt_tables.
    rt_tables = VALUE #( ( name = 'ZABT_BOLT_DRVIX' text = `Driver index (forms and their programs)` )
                         ( name = 'ZABT_BOLT_FCPLX' text = `Complexity per Smart Form` )
                         ( name = 'ZABT_BOLT_FILE'  text = `Files on the migration branches` )
                         ( name = 'ZABT_BOLT_HIST'  text = `Migration status history` )
                         ( name = 'ZABT_BOLT_LIB'   text = `Global reference library` )
                         ( name = 'ZABT_BOLT_MIG'   text = `Migrations (basic status)` )
                         ( name = 'ZABT_BOLT_SETUP' text = `Setup (no secrets)` ) ).
  ENDMETHOD.


  METHOD status_text.
    TYPES:
      BEGIN OF ty_job,
        jobname   TYPE tbtco-jobname,
        status    TYPE tbtco-status,
        enddate   TYPE tbtco-enddate,
        endtime   TYPE tbtco-endtime,
        sdlstrtdt TYPE tbtco-sdlstrtdt,
        sdlstrttm TYPE tbtco-sdlstrttm,
      END OF ty_job.
    DATA lt_jobs TYPE STANDARD TABLE OF ty_job WITH EMPTY KEY.

    DATA(lv_from) = CONV d( sy-datum - 7 ).
    " F finished, A cancelled, R running, S released, P scheduled, Y ready, Z put active.
    SELECT o~jobname, o~status, o~enddate, o~endtime, o~sdlstrtdt, o~sdlstrttm
      FROM tbtco AS o
      INNER JOIN tbtcp AS p ON  p~jobname  = o~jobname
                            AND p~jobcount = o~jobcount
      WHERE p~progname = @iv_prog
        AND ( o~enddate >= @lv_from OR o~status IN ( 'R', 'S', 'P', 'Y', 'Z' ) )
      INTO TABLE @lt_jobs.

    DATA(lt_done) = lt_jobs.
    DELETE lt_done WHERE status <> 'F' AND status <> 'A'.
    SORT lt_done BY enddate DESCENDING endtime DESCENDING.
    DATA(lt_next) = lt_jobs.
    DELETE lt_next WHERE status <> 'S'.
    SORT lt_next BY sdlstrtdt ASCENDING sdlstrttm ASCENDING.

    rv_text = `Background: `.
    IF line_exists( lt_jobs[ status = 'R' ] ).
      rv_text = |{ rv_text }running now. |.
    ENDIF.
    IF lt_done IS NOT INITIAL.
      DATA(ls_done) = lt_done[ 1 ].
      rv_text = |{ rv_text }last { ls_done-enddate DATE = USER } { ls_done-endtime TIME = USER } | &&
                |{ COND string( WHEN ls_done-status = 'A' THEN `CANCELLED (see SM37)` ELSE `finished` ) }|.
    ELSE.
      rv_text = |{ rv_text }no run in the last 7 days|.
    ENDIF.
    IF lt_next IS NOT INITIAL.
      DATA(ls_next) = lt_next[ 1 ].
      rv_text = |{ rv_text }; next { ls_next-sdlstrtdt DATE = USER } { ls_next-sdlstrttm TIME = USER } ({ ls_next-jobname })|.
    ELSEIF iv_job IS NOT INITIAL.
      rv_text = |{ rv_text } - NOT SCHEDULED: tick "Schedule as background job"|.
    ENDIF.
  ENDMETHOD.


  METHOD start_tcode.
    " A transaction of a later install increment may not exist yet.
    SELECT SINGLE tcode FROM tstc WHERE tcode = @iv_tcode INTO @DATA(lv_found).
    IF sy-subrc <> 0.
      MESSAGE |Transaction { iv_tcode } does not exist on { sy-sysid } - pull Bolt with abapGit first.| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.
    TRY.
        CALL TRANSACTION lv_found WITH AUTHORITY-CHECK.
      CATCH cx_sy_authorization_error.
        MESSAGE |You are not authorized for transaction { iv_tcode } (S_TCODE).| TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.


  METHOD schedule.
    DATA lv_count    TYPE btcjobcnt.
    DATA lv_answer   TYPE c LENGTH 1.
    DATA lv_question TYPE c LENGTH 400.
    DATA lv_minutes  TYPE btcpmin.
    DATA lv_date     TYPE d.
    DATA lv_time     TYPE t VALUE '020000'.

    DATA(lv_user) = COND syuname( WHEN iv_user IS INITIAL THEN sy-uname ELSE iv_user ).

    " Never twice: a released / scheduled / ready job of this program exists already?
    SELECT SINGLE o~jobname FROM tbtco AS o
      INNER JOIN tbtcp AS p ON  p~jobname  = o~jobname
                            AND p~jobcount = o~jobcount
      WHERE p~progname = @iv_prog
        AND o~status IN ( 'S', 'P', 'Y', 'Z' )
      INTO @DATA(lv_existing).
    IF sy-subrc = 0.
      MESSAGE |{ iv_prog } is already scheduled (job { lv_existing }) - see SM37.| TYPE 'S'.
      RETURN.
    ENDIF.

    DATA(lv_when) = COND string( WHEN iv_minutes > 0 THEN |every { iv_minutes } minutes, starting now|
                                 ELSE `daily at 02:00, starting tomorrow` ).
    lv_question = |Create job { iv_job } for { iv_prog }, { lv_when }, running under user { lv_user }?|.
    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar              = 'Schedule background job'
        text_question         = lv_question
        text_button_1         = 'Schedule'
        text_button_2         = 'Cancel'
        display_cancel_button = abap_false
      IMPORTING
        answer                = lv_answer
      EXCEPTIONS
        OTHERS                = 1.
    IF sy-subrc <> 0 OR lv_answer <> '1'.
      RETURN.
    ENDIF.

    CALL FUNCTION 'JOB_OPEN'
      EXPORTING
        jobname          = iv_job
      IMPORTING
        jobcount         = lv_count
      EXCEPTIONS
        OTHERS           = 1.
    IF sy-subrc <> 0.
      MESSAGE |Job { iv_job } could not be created (JOB_OPEN).| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " The program runs with its default selection (as on its selection screen).
    SUBMIT (iv_prog) USER lv_user VIA JOB iv_job NUMBER lv_count AND RETURN.
    IF sy-subrc <> 0.
      CALL FUNCTION 'BP_JOB_DELETE'
        EXPORTING
          jobcount = lv_count
          jobname  = iv_job
        EXCEPTIONS
          OTHERS   = 1.
      MESSAGE |{ iv_prog } could not be added to job { iv_job } (user { lv_user } - authorization S_BTCH_NAM?).| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    IF iv_minutes > 0.
      lv_minutes = iv_minutes.
      CALL FUNCTION 'JOB_CLOSE'
        EXPORTING
          jobcount  = lv_count
          jobname   = iv_job
          strtimmed = abap_true
          prdmins   = lv_minutes
        EXCEPTIONS
          OTHERS    = 1.
    ELSE.
      lv_date = sy-datum + 1.
      CALL FUNCTION 'JOB_CLOSE'
        EXPORTING
          jobcount  = lv_count
          jobname   = iv_job
          sdlstrtdt = lv_date
          sdlstrttm = lv_time
          prddays   = 1
        EXCEPTIONS
          OTHERS    = 1.
    ENDIF.
    IF sy-subrc <> 0.
      MESSAGE |Job { iv_job } was created but not released - release it in SM37.| TYPE 'S' DISPLAY LIKE 'W'.
      RETURN.
    ENDIF.
    MESSAGE |Job { iv_job } scheduled: { lv_when }.| TYPE 'S'.
  ENDMETHOD.


  METHOD show_table.
    DATA lr_data TYPE REF TO data.
    FIELD-SYMBOLS <lft_data> TYPE STANDARD TABLE.

    " Only the listed Bolt tables - never the secrets table.
    DATA(lt_tables) = bolt_tables( ).
    IF NOT line_exists( lt_tables[ name = iv_table ] ).
      MESSAGE |{ iv_table } is not a Bolt table that can be displayed here.| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.
    CREATE DATA lr_data TYPE STANDARD TABLE OF (iv_table).
    ASSIGN lr_data->* TO <lft_data>.
    DATA(lv_rows) = COND i( WHEN iv_rows > 0 THEN iv_rows ELSE 500 ).
    SELECT * FROM (iv_table)
      ORDER BY PRIMARY KEY
      INTO TABLE @<lft_data>
      UP TO @lv_rows ROWS.

    TRY.
        cl_salv_table=>factory( IMPORTING r_salv_table = DATA(lo_alv)
                                CHANGING  t_table      = <lft_data> ).
        lo_alv->get_functions( )->set_all( abap_true ).
        lo_alv->get_columns( )->set_optimize( abap_true ).
        lo_alv->get_display_settings( )->set_list_header(
          CONV #( |{ iv_table } - { lines( <lft_data> ) } row(s), display only| ) ).
        lo_alv->display( ).
      CATCH cx_salv_msg INTO DATA(lx_salv).
        MESSAGE lx_salv->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.

ENDCLASS.


INITIALIZATION.
  " Texts of the screen (checked to fit 79 / 75 characters when generated).
  t_b0 = `Bolt - technical programs (the daily work is in the Bolt Fiori app)`.
  t_o1 = `New system: 4 Self-test; 2 once in background (F9); 1 and 2 scheduled as`.
  t_o2 = `jobs (tick "Schedule as background job"); 3 Import if migrations started`.
  t_o3 = `before Bolt. Choose an entry and press Execute (F8): a program opens its own`.
  t_o4 = `selection screen through its transaction - F9 there runs it in background.`.
  t_br = `Choose`.
  t_h1 = `Scheduled jobs`.
  t_r1 = `1  ZABBOLTSYNC     Read statuses, send drafts (every 15 minutes)`.
  t_r2 = `2  ZABBOLTDRVIX    Driver index and complexity (daily)`.
  t_h2 = `One-time and on-request runs`.
  t_r3 = `3  ZABBOLTIMPORT   Import migrations from GitHub`.
  t_r4 = `4  ZABBOLTTEST     Backend self-test (export, GitHub, AI)`.
  t_h3 = `Maintenance and checks`.
  t_r5 = `5  Bolt tables     Display one table (read only - choose it below)`.
  t_r6 = `6  SM37            Background jobs (Bolt jobs start with Z_AB_)`.
  t_r7 = `7  STVARV          Switches, e.g. ZAB_BOLT_NOTIFY_OFF (e-mails off)`.
  t_r8 = `8  SOST            E-mails sent by Bolt`.
  t_r9 = `9  STRUST          Certificates for GitHub and the AI provider (HTTPS)`.
  t_bo = `Options`.
  t_b1 = `1  ZABBOLTSYNC - ZABR_BOLT_SYNC - read statuses and send drafts`.
  t_11 = `What: reads the status file of every open migration from GitHub (status,`.
  t_12 = `      waiting on, history) and sends drafts that are not on GitHub yet.`.
  t_13 = `When: job Z_AB_HR_BOLT_SYNC every 15 minutes - tick "Schedule as`.
  t_14 = `      background job" once. Run it at once only to catch up.`.
  t_b2 = `2  ZABBOLTDRVIX - ZABR_BOLT_DRIVER_INDEX - driver index and complexity`.
  t_21 = `What: finds the driver programs of every custom Smart Form and rates new`.
  t_22 = `      and changed forms for the Smart Forms tab (complexity).`.
  t_23 = `When: once after installation (in background - F9), then job`.
  t_24 = `      Z_AB_DA_BOLT_DRIVER_INDEX daily at 02:00 - tick "Schedule as job".`.
  t_25 = `How:  Test run shows without saving; "Recalculate all complexity" rates`.
  t_26 = `      every form again.`.
  t_b3 = `3  ZABBOLTIMPORT - ZABR_BOLT_IMPORT - import migrations from GitHub`.
  t_31 = `What: brings migrations started before Bolt (web app, other systems) into`.
  t_32 = `      the Migrations tab and adds missing complexity. Nothing goes to GitHub.`.
  t_33 = `When: once after installation, and when migrations were started elsewhere.`.
  t_34 = `How:  Test run first (default), read the list, then run without Test run;`.
  t_35 = `      enter the Fiori user as Initiator. Any user ID may run it.`.
  t_b4 = `4  ZABBOLTTEST - ZABR_BOLT_SELFTEST - backend self-test`.
  t_41 = `What: exports one Smart Form the way Commit does (legacy grab, XML, styles)`.
  t_42 = `      and checks the GitHub connection and the AI provider.`.
  t_43 = `When: after installation or an upgrade, or when sending to GitHub fails.`.
  t_b5 = `5-9  Maintenance and checks`.
  t_51 = `Bolt tables are display only: Bolt keeps them itself (Fiori app, jobs). The`.
  t_52 = `settings are changed on the Setup page of the Fiori app. Secrets (GitHub`.
  t_53 = `token, AI key) are never shown. 6-9 open the standard SAP transactions.`.

AT SELECTION-SCREEN OUTPUT.
  " The table list of option 5.
  DATA(gt_values) = VALUE vrm_values( FOR ls_table IN lcl_console=>bolt_tables( )
                                      ( key = ls_table-name text = |{ ls_table-name } - { ls_table-text }| ) ).
  CALL FUNCTION 'VRM_SET_VALUES'
    EXPORTING
      id     = 'P_TAB'
      values = gt_values
    EXCEPTIONS
      OTHERS = 1.
  " The background runs are read again every time the screen is shown,
  " also when a program started from here returns.
  t_1j = lcl_console=>status_text( iv_prog = 'ZABR_BOLT_SYNC'         iv_job = `Z_AB_HR_BOLT_SYNC` ).
  t_2j = lcl_console=>status_text( iv_prog = 'ZABR_BOLT_DRIVER_INDEX' iv_job = `Z_AB_DA_BOLT_DRIVER_INDEX` ).
  t_3j = lcl_console=>status_text( iv_prog = 'ZABR_BOLT_IMPORT'       iv_job = `` ).
  t_4j = lcl_console=>status_text( iv_prog = 'ZABR_BOLT_SELFTEST'     iv_job = `` ).

START-OF-SELECTION.
  CASE abap_true.
    WHEN rb_sync.
      IF cb_job = abap_true.
        lcl_console=>schedule( iv_prog = 'ZABR_BOLT_SYNC' iv_job = 'Z_AB_HR_BOLT_SYNC' iv_user = p_jobusr iv_minutes = 15 ).
      ELSE.
        lcl_console=>start_tcode( 'ZABBOLTSYNC' ).
      ENDIF.
    WHEN rb_drix.
      IF cb_job = abap_true.
        lcl_console=>schedule( iv_prog = 'ZABR_BOLT_DRIVER_INDEX' iv_job = 'Z_AB_DA_BOLT_DRIVER_INDEX' iv_user = p_jobusr iv_minutes = 0 ).
      ELSE.
        lcl_console=>start_tcode( 'ZABBOLTDRVIX' ).
      ENDIF.
    WHEN rb_impt.
      lcl_console=>start_tcode( 'ZABBOLTIMPORT' ).
    WHEN rb_test.
      lcl_console=>start_tcode( 'ZABBOLTTEST' ).
    WHEN rb_tabl.
      lcl_console=>show_table( iv_table = p_tab iv_rows = p_rows ).
    WHEN rb_jobs.
      lcl_console=>start_tcode( 'SM37' ).
    WHEN rb_vars.
      lcl_console=>start_tcode( 'STVARV' ).
    WHEN rb_mail.
      lcl_console=>start_tcode( 'SOST' ).
    WHEN rb_cert.
      lcl_console=>start_tcode( 'STRUST' ).
  ENDCASE.
