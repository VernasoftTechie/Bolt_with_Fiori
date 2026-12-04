"! <p class="shorttext synchronized">Bolt with Fiori - import migrations from GitHub</p>
"! v2.3.0: takes over migrations that are on GitHub but not in this system's
"! Bolt tables - tickets started with the Bolt Console web app, or committed
"! from another SAP system. For every branch with the configured prefix:
"!   - the branch's status file (status folder, *_status.md) is read with the
"!     same parser as the sync job (ZCL_AB_BOLT_STATUS_FILE);
"!   - the branch must own that status file (its title gives this branch name),
"!     so copied test branches are skipped;
"!   - one ZABT_BOLT_MIG row (serial, form, branch, status, dates, complexity),
"!     one ZABT_BOLT_HIST row per status-file entry plus an IMPORTED row, and
"!     one ZABT_BOLT_FILE row per reference file are written.
"! Complexity: from the Queued entry (Bolt tickets); web-app tickets have none
"! there, so it is calculated from the Smart Form of this system (v2.4.1).
"! Nothing is written to GitHub. Rows already in Bolt (same branch, or same
"! form and run) are never touched - except that a missing complexity is
"! added (v2.4.1: the web-app tickets imported with v2.3.x). The serial number written by Bolt into the
"! Queued entry is kept when it is free here, otherwise the next free one is
"! given. Afterwards ZABR_BOLT_SYNC keeps the imported migrations current.
"! Direct table writes (not EML): the import must keep the original creation
"! time and initiator, which the managed BO would overwrite. Called only by
"! ZABR_BOLT_IMPORT (any user ID), under the same serial-number lock as
"! the Commit of the Smart Forms tab.
CLASS zcl_ab_bolt_import DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_log,
        branch     TYPE string,
        form_name  TYPE string,
        serial_no  TYPE i,
        mig_status TYPE string,
        entries    TYPE i,
        files      TYPE i,
        result     TYPE string,
        text       TYPE string,
      END OF ty_log,
      ty_t_log TYPE STANDARD TABLE OF ty_log WITH EMPTY KEY.

    "! What Bolt wrote into the Queued entry (empty for web-app tickets).
    TYPES:
      BEGIN OF ty_queued,
        serial_no       TYPE i,
        user            TYPE string,
        sysid           TYPE string,
        client          TYPE string,
        complexity      TYPE string,
        complexity_info TYPE string,
      END OF ty_queued.

    "! History event of a status-file heading. stop: 1 = stop requested, 2 = resumed, 0 = unchanged.
    TYPES:
      BEGIN OF ty_event,
        event      TYPE zabt_bolt_hist-hist_event,
        actor      TYPE zabt_bolt_hist-actor,
        status     TYPE zabt_bolt_mig-mig_status,
        waiting_on TYPE zabt_bolt_mig-waiting_on,
        stop       TYPE i,
      END OF ty_event.

    CONSTANTS:
      BEGIN OF gc_result,
        imported  TYPE string VALUE `Imported`,
        to_import TYPE string VALUE `To import (test run)`,
        skipped   TYPE string VALUE `Skipped`,
        cplx_add  TYPE string VALUE `Complexity added`,
        cplx_test TYPE string VALUE `Complexity to add (test run)`,
        failed    TYPE string VALUE `Failed`,
      END OF gc_result.

    "! iv_test      = read and report only, nothing saved
    "! iv_all_forms = also import forms that do not exist on this system
    "! iv_owner     = initiator when the user of the Queued entry is not a user here
    "! iv_pattern   = branch name pattern (CP), * = every branch with the prefix
    METHODS constructor
      IMPORTING iv_test      TYPE abap_bool DEFAULT abap_true
                iv_all_forms TYPE abap_bool DEFAULT abap_false
                iv_owner     TYPE syuname DEFAULT sy-uname
                iv_pattern   TYPE string DEFAULT `*`.

    METHODS run
      RETURNING VALUE(rt_log) TYPE ty_t_log
      RAISING   zcx_ab_bolt.

    "! 2026-11-23T16:05:11.535Z -> time stamp (UTC); initial when unreadable.
    CLASS-METHODS iso_to_ts
      IMPORTING iv_iso       TYPE csequence
      RETURNING VALUE(rv_ts) TYPE timestampl.

    CLASS-METHODS read_queued
      IMPORTING it_entries       TYPE zcl_ab_bolt_status_file=>ty_t_entry
      RETURNING VALUE(rs_queued) TYPE ty_queued.

    CLASS-METHODS event_of_heading
      IMPORTING iv_heading      TYPE csequence
      RETURNING VALUE(rs_event) TYPE ty_event.

    "! Run number from the branch name (<name>-r<n>), 1 without the suffix.
    CLASS-METHODS run_of
      IMPORTING iv_branch     TYPE csequence
      RETURNING VALUE(rv_run) TYPE i.

    "! True when the status file belongs to this branch: its title is the branch
    "! name (web app) or gives it through the branch naming rule (with -r<n>).
    CLASS-METHODS owns_branch
      IMPORTING iv_title      TYPE csequence
                iv_branch     TYPE csequence
                iv_prefix     TYPE csequence
      RETURNING VALUE(rv_own) TYPE abap_bool.

    "! Smart Form name: the legacy-grab snapshot <FORM>.md in the reference
    "! folder, else the status-file title without the branch prefix.
    CLASS-METHODS form_of
      IMPORTING iv_title       TYPE csequence
                iv_prefix      TYPE csequence
                it_items       TYPE zcl_ab_bolt_github=>ty_t_item
      RETURNING VALUE(rv_form) TYPE string.

    CLASS-METHODS kind_of
      IMPORTING iv_name        TYPE csequence
      RETURNING VALUE(rv_kind) TYPE zabt_bolt_file-file_kind.

  PROTECTED SECTION.
  PRIVATE SECTION.
    TYPES ty_t_hist TYPE STANDARD TABLE OF zabt_bolt_hist WITH EMPTY KEY.
    TYPES ty_t_file TYPE STANDARD TABLE OF zabt_bolt_file WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_import,
        mig       TYPE zabt_bolt_mig,
        hist      TYPE ty_t_hist,
        files     TYPE ty_t_file,
        serial    TYPE i,
        queued_at TYPE timestampl,
        log       TYPE ty_log,
      END OF ty_import,
      ty_t_import TYPE STANDARD TABLE OF ty_import WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_known,
        mig_uuid    TYPE zabt_bolt_mig-mig_uuid,
        serial_no   TYPE zabt_bolt_mig-serial_no,
        form_name   TYPE zabt_bolt_mig-form_name,
        run_no      TYPE zabt_bolt_mig-run_no,
        branch_name TYPE zabt_bolt_mig-branch_name,
        complexity  TYPE zabt_bolt_mig-complexity,
      END OF ty_known,
      ty_t_known TYPE STANDARD TABLE OF ty_known WITH EMPTY KEY.

    DATA gv_test      TYPE abap_bool.
    DATA gv_all_forms TYPE abap_bool.
    DATA gv_owner     TYPE syuname.
    DATA gv_pattern   TYPE string.
    DATA gs_setup     TYPE zabt_bolt_setup.
    DATA gv_prefix    TYPE string.
    DATA gv_folder    TYPE string.
    DATA gt_known     TYPE ty_t_known.
    DATA go_github    TYPE REF TO zcl_ab_bolt_github.

    "! Reads one branch; the result's log-result is Skipped when it is not imported.
    METHODS read_branch
      IMPORTING is_branch        TYPE zcl_ab_bolt_github=>ty_branch
      RETURNING VALUE(rs_import) TYPE ty_import
      RAISING   zcx_ab_bolt.

    METHODS build_history
      IMPORTING is_read          TYPE zcl_ab_bolt_mig_svc=>ty_read
                iv_user          TYPE syuname
                iv_commit_sha    TYPE string
      RETURNING VALUE(rt_hist)   TYPE ty_t_hist
      RAISING   zcx_ab_bolt.

    CLASS-METHODS new_uuid
      RETURNING VALUE(rv_uuid) TYPE sysuuid_x16
      RAISING   zcx_ab_bolt.

    METHODS assign_serials
      CHANGING ct_import TYPE ty_t_import.

    METHODS mark_superseded
      CHANGING ct_import TYPE ty_t_import.

    METHODS skip
      IMPORTING iv_text          TYPE string
      CHANGING  cs_import        TYPE ty_import.

    METHODS lock
      RAISING zcx_ab_bolt.

    METHODS unlock.

    CLASS-METHODS cut
      IMPORTING iv_text        TYPE csequence
                iv_len         TYPE i DEFAULT 255
      RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.



CLASS zcl_ab_bolt_import IMPLEMENTATION.

  METHOD constructor.
    gv_test      = iv_test.
    gv_all_forms = iv_all_forms.
    gv_owner     = COND #( WHEN iv_owner IS INITIAL THEN sy-uname ELSE iv_owner ).
    " IS INITIAL takes no built-in function as operand (BUILD_ISSUES_LOG B22).
    gv_pattern   = condense( iv_pattern ).
    IF gv_pattern IS INITIAL.
      gv_pattern = `*`.
    ENDIF.
  ENDMETHOD.


  METHOD run.
    DATA lt_import TYPE ty_t_import.

    gs_setup = zcl_ab_bolt_config=>get_setup( ).
    IF gs_setup-gh_token_set = abap_false OR gs_setup-gh_repo IS INITIAL.
      RAISE EXCEPTION NEW zcx_ab_bolt( iv_text = `GitHub is not set up yet - connect it and set the repository on the Setup page first.` ).
    ENDIF.
    go_github = zcl_ab_bolt_github=>from_setup( ).
    gv_folder = zcl_ab_bolt_config=>clean_folder( iv_folder  = gs_setup-status_folder
                                                  iv_default = zcl_ab_bolt_config=>gc_default_status ).
    " Branch prefix exactly as the Commit builds branch names ("<prefix>-<form>").
    DATA(lv_probe) = zcl_ab_bolt_status_file=>branch_name( iv_display_name = `x`
                                                            iv_prefix       = condense( CONV string( gs_setup-gh_branch_pfx ) ) ).
    gv_prefix = substring( val = lv_probe len = strlen( lv_probe ) - 1 ).

    " The serial-number lock of the Commit: nobody commits while serials are given.
    IF gv_test = abap_false.
      lock( ).
    ENDIF.

    TRY.
        SELECT mig_uuid, serial_no, form_name, run_no, branch_name, complexity FROM zabt_bolt_mig
          ORDER BY serial_no
          INTO TABLE @gt_known.

        LOOP AT go_github->list_branches( gv_prefix ) INTO DATA(ls_branch).
          IF NOT ls_branch-name CP gv_pattern.
            CONTINUE.
          ENDIF.
          TRY.
              APPEND read_branch( ls_branch ) TO lt_import.
            CATCH zcx_ab_bolt INTO DATA(lx_branch).
              APPEND VALUE #( log = VALUE #( branch = ls_branch-name
                                             result = gc_result-failed
                                             text   = lx_branch->get_text( ) ) ) TO lt_import.
          ENDTRY.
        ENDLOOP.

        SORT lt_import BY queued_at log-branch.
        " Two branches for the same form and run: the older one is imported.
        DATA lt_seen TYPE string_table.
        LOOP AT lt_import ASSIGNING FIELD-SYMBOL(<lfs_dup>) WHERE log-result = gc_result-imported.
          DATA(lv_key) = |{ <lfs_dup>-mig-form_name }/{ <lfs_dup>-mig-run_no }|.
          IF line_exists( lt_seen[ table_line = lv_key ] ).
            skip( EXPORTING iv_text = |{ <lfs_dup>-mig-form_name } run { <lfs_dup>-mig-run_no } is imported from an older branch in this run.|
                  CHANGING  cs_import = <lfs_dup> ).
          ELSE.
            APPEND lv_key TO lt_seen.
          ENDIF.
        ENDLOOP.
        assign_serials( CHANGING ct_import = lt_import ).
        mark_superseded( CHANGING ct_import = lt_import ).

        DATA lt_mig  TYPE STANDARD TABLE OF zabt_bolt_mig WITH EMPTY KEY.
        DATA lt_hist TYPE ty_t_hist.
        DATA lt_file TYPE ty_t_file.
        LOOP AT lt_import ASSIGNING FIELD-SYMBOL(<lfs_import>) WHERE log-result = gc_result-imported.
          APPEND <lfs_import>-mig TO lt_mig.
          APPEND LINES OF <lfs_import>-hist TO lt_hist.
          APPEND LINES OF <lfs_import>-files TO lt_file.
          IF gv_test = abap_true.
            <lfs_import>-log-result = gc_result-to_import.
          ENDIF.
        ENDLOOP.

        IF gv_test = abap_false AND lt_mig IS NOT INITIAL.
          MODIFY zabt_bolt_mig FROM TABLE @lt_mig.
          MODIFY zabt_bolt_hist FROM TABLE @lt_hist.
          IF lt_file IS NOT INITIAL.
            MODIFY zabt_bolt_file FROM TABLE @lt_file.
          ENDIF.
          COMMIT WORK AND WAIT.
        ENDIF.

        " Missing complexity of migrations already in Bolt (v2.4.1). Only the two
        " fields are set, so nothing else of a row the sync job may be updating is overwritten.
        DATA(lv_cplx_now) = zcl_ab_bolt_config=>now( ).
        LOOP AT lt_import ASSIGNING FIELD-SYMBOL(<lfs_cplx>) WHERE log-result = gc_result-cplx_add.
          IF gv_test = abap_true.
            <lfs_cplx>-log-result = gc_result-cplx_test.
            CONTINUE.
          ENDIF.
          UPDATE zabt_bolt_mig SET complexity      = @<lfs_cplx>-mig-complexity,
                                   complexity_info = @<lfs_cplx>-mig-complexity_info,
                                   local_changed   = @lv_cplx_now
            WHERE mig_uuid = @<lfs_cplx>-mig-mig_uuid
              AND complexity = @space.
        ENDLOOP.
        IF gv_test = abap_false AND line_exists( lt_import[ log-result = gc_result-cplx_add ] ).
          COMMIT WORK AND WAIT.
        ENDIF.

      CLEANUP.
        IF gv_test = abap_false.
          unlock( ).
        ENDIF.
    ENDTRY.
    IF gv_test = abap_false.
      unlock( ).
    ENDIF.

    rt_log = VALUE #( FOR ls_import IN lt_import ( ls_import-log ) ).
  ENDMETHOD.


  METHOD read_branch.
    DATA lv_status_path TYPE string.

    rs_import-log-branch = is_branch-name.
    rs_import-log-result = gc_result-imported.

    " 1. Already in Bolt on this system?
    READ TABLE gt_known INTO DATA(ls_known) WITH KEY branch_name = is_branch-name.
    IF sy-subrc = 0.
      rs_import-log-form_name = condense( CONV string( ls_known-form_name ) ).
      rs_import-log-serial_no = ls_known-serial_no.
      skip( EXPORTING iv_text = |Already in Bolt (serial no. { ls_known-serial_no }).| CHANGING cs_import = rs_import ).
      " v2.4.1: a migration imported without complexity gets it from the Smart Form here.
      IF ls_known-complexity IS INITIAL.
        DATA(ls_known_signal) = zcl_ab_bolt_form_export=>complexity_of_form( rs_import-log-form_name ).
        IF ls_known_signal-ok = abap_true.
          rs_import-mig-mig_uuid        = ls_known-mig_uuid.
          rs_import-mig-complexity      = ls_known_signal-level.
          rs_import-mig-complexity_info = cut( ls_known_signal-headline ).
          rs_import-log-result = gc_result-cplx_add.
          rs_import-log-text   = |Already in Bolt (serial no. { ls_known-serial_no }); complexity { to_upper( ls_known_signal-level ) } | &&
                                 |from the Smart Form on { sy-sysid }: { ls_known_signal-headline }|.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.

    " 2. The status file: <status folder>/*_status.md; the branch's own slug first.
    DATA(lt_folder) = go_github->list_folder( iv_branch = is_branch-name iv_path = gv_folder ).
    DATA(lv_stem) = is_branch-name.
    IF gv_prefix IS NOT INITIAL AND strlen( lv_stem ) > strlen( gv_prefix )
       AND substring( val = lv_stem len = strlen( gv_prefix ) ) = gv_prefix.
      lv_stem = substring( val = lv_stem off = strlen( gv_prefix ) ).
    ENDIF.
    DATA(lv_own_name) = |{ zcl_ab_bolt_status_file=>form_slug( lv_stem ) }_status.md|.
    LOOP AT lt_folder INTO DATA(ls_item) WHERE type = `file` AND name CP '*_status.md'.
      IF lv_status_path IS INITIAL OR ls_item-name = lv_own_name.
        lv_status_path = ls_item-path.
        DATA(lv_status_name) = ls_item-name.
      ENDIF.
    ENDLOOP.
    IF lv_status_path IS INITIAL.
      skip( EXPORTING iv_text = |No status file in { gv_folder } - not a Bolt migration branch.| CHANGING cs_import = rs_import ).
      RETURN.
    ENDIF.

    DATA(ls_content) = go_github->get_file( iv_branch = is_branch-name iv_path = lv_status_path ).
    DATA ls_read TYPE zcl_ab_bolt_mig_svc=>ty_read.
    ls_read-found   = ls_content-found.
    ls_read-sha     = ls_content-sha.
    ls_read-status  = zcl_ab_bolt_status_file=>parse( ls_content-text ).
    ls_read-entries = zcl_ab_bolt_status_file=>timeline( ls_read-status-body ).

    " 3. The status file must belong to this branch (a copied test branch does not).
    IF owns_branch( iv_title = ls_read-status-title iv_branch = is_branch-name iv_prefix = gs_setup-gh_branch_pfx ) = abap_false.
      skip( EXPORTING iv_text = |The status file belongs to "{ ls_read-status-title }", not to this branch (copy or test branch).|
            CHANGING  cs_import = rs_import ).
      RETURN.
    ENDIF.

    " 4. The Smart Form.
    DATA(lt_ref) = go_github->list_folder( iv_branch = is_branch-name iv_path = is_branch-name ).
    DATA(lv_form) = form_of( iv_title = ls_read-status-title iv_prefix = gs_setup-gh_branch_pfx it_items = lt_ref ).
    rs_import-log-form_name  = lv_form.
    rs_import-log-mig_status = zcl_ab_bolt_status_file=>label_for( ls_read-status-status ).
    rs_import-log-entries    = lines( ls_read-entries ).
    DATA(lv_run) = run_of( is_branch-name ).

    DATA(ls_form) = zcl_ab_bolt_form_catalog=>get( lv_form ).
    IF ls_form IS INITIAL AND gv_all_forms = abap_false.
      skip( EXPORTING iv_text = |Smart Form { lv_form } does not exist on system { sy-sysid } (tick "Also forms not on this system").|
            CHANGING  cs_import = rs_import ).
      RETURN.
    ENDIF.
    LOOP AT gt_known INTO ls_known WHERE form_name = lv_form AND run_no = lv_run.
      skip( EXPORTING iv_text = |{ lv_form } run { lv_run } is already in Bolt as serial no. { ls_known-serial_no } on branch { ls_known-branch_name }.|
            CHANGING  cs_import = rs_import ).
      RETURN.
    ENDLOOP.

    " 5. The rows.
    DATA(ls_queued) = read_queued( ls_read-entries ).
    " Web-app tickets have no complexity line in the Queued entry (v2.4.1).
    IF ls_queued-complexity IS INITIAL AND ls_form IS NOT INITIAL.
      DATA(ls_signal) = zcl_ab_bolt_form_export=>complexity_of_form( lv_form ).
      IF ls_signal-ok = abap_true.
        ls_queued-complexity      = ls_signal-level.
        ls_queued-complexity_info = ls_signal-headline.
      ENDIF.
    ENDIF.
    rs_import-serial    = ls_queued-serial_no.
    rs_import-queued_at = COND #( WHEN ls_read-entries IS NOT INITIAL THEN iso_to_ts( ls_read-entries[ 1 ]-at ) ).
    DATA(lv_now) = zcl_ab_bolt_config=>now( ).
    IF rs_import-queued_at IS INITIAL.
      rs_import-queued_at = lv_now.
    ENDIF.

    DATA lv_user TYPE syuname.
    IF ls_queued-user IS NOT INITIAL.
      lv_user = to_upper( ls_queued-user ).
      SELECT SINGLE bname FROM usr02 WHERE bname = @lv_user INTO @DATA(lv_bname).
      IF sy-subrc <> 0.
        CLEAR lv_user.
      ENDIF.
    ENDIF.
    DATA(lv_initiator) = COND syuname( WHEN lv_user IS NOT INITIAL THEN lv_user ELSE gv_owner ).

    " Dates of the progress analysis, from the entries.
    DATA lv_picked TYPE timestampl.
    DATA lv_stopped_at TYPE timestampl.
    " Picked up = the first "Picked up..." entry, else the first entry after Queued.
    DATA lv_completed TYPE timestampl.
    LOOP AT ls_read-entries INTO DATA(ls_entry) FROM 2.
      IF event_of_heading( ls_entry-heading )-stop = 1.
        lv_stopped_at = iso_to_ts( ls_entry-at ).
      ENDIF.
    ENDLOOP.
    LOOP AT ls_read-entries INTO ls_entry FROM 2 WHERE heading CP 'Picked up*'.
      lv_picked = iso_to_ts( ls_entry-at ).
      EXIT.
    ENDLOOP.
    IF lv_picked IS INITIAL AND lines( ls_read-entries ) >= 2.
      lv_picked = iso_to_ts( ls_read-entries[ 2 ]-at ).
    ENDIF.
    IF ls_read-status-status = zcl_ab_bolt_config=>gc_status-queued.
      CLEAR lv_picked.
    ENDIF.
    IF ls_read-status-status = zcl_ab_bolt_config=>gc_status-completed.
      lv_completed = iso_to_ts( ls_read-status-updated_at ).
      IF lv_completed IS INITIAL AND ls_read-entries IS NOT INITIAL.
        lv_completed = iso_to_ts( ls_read-entries[ lines( ls_read-entries ) ]-at ).
      ENDIF.
    ENDIF.

    DATA(lv_mig_uuid) = new_uuid( ).
    rs_import-mig = VALUE #( mig_uuid        = lv_mig_uuid
                             form_name       = lv_form
                             form_descr      = cut( iv_text = ls_form-description iv_len = 80 )
                             dev_package     = ls_form-dev_package
                             driver_progs    = cut( ls_form-driver_progs )
                             output_types    = cut( ls_form-output_types )
                             run_no          = lv_run
                             superseded      = abap_false
                             branch_name     = is_branch-name
                             form_slug       = substring_before( val = lv_status_name sub = `_status.md` )
                             push_status     = zcl_ab_bolt_config=>gc_push-pushed
                             push_msg        = cut( |Imported from GitHub by { sy-uname } - the branch existed before Bolt tracked it on this system.| )
                             push_attempts   = 0
                             pushed_at       = rs_import-queued_at
                             commit_sha      = is_branch-sha
                             mig_status      = ls_read-status-status
                             waiting_on      = ls_read-status-waiting_on
                             stopped         = ls_read-status-stop
                             claimed_by      = ls_read-status-claimed_by
                             status_updated  = ls_read-status-updated_at
                             status_sha      = ls_read-sha
                             last_sync_at    = lv_now
                             picked_up_at    = lv_picked
                             stopped_at      = COND #( WHEN ls_read-status-stop = abap_true THEN lv_stopped_at )
                             completed_at    = lv_completed
                             complexity      = to_lower( ls_queued-complexity )
                             complexity_info = cut( ls_queued-complexity_info )
                             source_sysid    = ls_queued-sysid
                             source_client   = ls_queued-client
                             created_by      = lv_initiator
                             created_at      = rs_import-queued_at
                             changed_by      = sy-uname
                             changed_at      = lv_now
                             local_changed   = lv_now ).

    rs_import-hist = build_history( is_read       = ls_read
                                    iv_user       = lv_user
                                    iv_commit_sha = is_branch-sha ).
    LOOP AT rs_import-hist ASSIGNING FIELD-SYMBOL(<lfs_hist>).
      <lfs_hist>-mig_uuid = lv_mig_uuid.
    ENDLOOP.

    " Reference files (<branch>/...) and the status file.
    LOOP AT lt_ref INTO DATA(ls_ref) WHERE type = `file`.
      APPEND VALUE #( mig_uuid   = lv_mig_uuid
                      file_uuid  = new_uuid( )
                      file_kind  = kind_of( ls_ref-name )
                      file_name  = ls_ref-name
                      file_path  = ls_ref-path
                      size_bytes = ls_ref-size
                      commit_sha = is_branch-sha
                      pushed_at  = rs_import-queued_at
                      pushed_by  = lv_initiator
                      removed    = abap_false ) TO rs_import-files.
    ENDLOOP.
    APPEND VALUE #( mig_uuid   = lv_mig_uuid
                    file_uuid  = new_uuid( )
                    file_kind  = zcl_ab_bolt_config=>gc_kind-status
                    file_name  = lv_status_name
                    file_path  = lv_status_path
                    size_bytes = strlen( ls_content-text )
                    commit_sha = is_branch-sha
                    pushed_at  = rs_import-queued_at
                    pushed_by  = lv_initiator
                    removed    = abap_false ) TO rs_import-files.
    rs_import-mig-files_count = lines( rs_import-files ).
    rs_import-log-files       = lines( rs_import-files ).

    IF ls_form IS INITIAL.
      rs_import-log-text = |Smart Form { lv_form } does not exist on system { sy-sysid } - imported for the record.|.
    ENDIF.
  ENDMETHOD.


  METHOD build_history.
    DATA lv_stopped TYPE abap_boolean.
    DATA(lv_last) = lines( is_read-entries ).

    LOOP AT is_read-entries INTO DATA(ls_entry).
      DATA(lv_index) = sy-tabix.
      DATA(ls_event) = event_of_heading( ls_entry-heading ).
      lv_stopped = SWITCH #( ls_event-stop WHEN 1 THEN abap_true WHEN 2 THEN abap_false ELSE lv_stopped ).
      " Intermediate engineer entries do not say which status they set - only the last one is known.
      IF lv_index = lv_last.
        ls_event-status     = is_read-status-status.
        ls_event-waiting_on = is_read-status-waiting_on.
      ENDIF.
      APPEND VALUE #( hist_uuid  = new_uuid( )
                      event_at   = iso_to_ts( ls_entry-at )
                      hist_event = ls_event-event
                      actor      = ls_event-actor
                      event_user = COND #( WHEN ls_event-event = zcl_ab_bolt_config=>gc_event-committed THEN iv_user )
                      mig_status = ls_event-status
                      waiting_on = ls_event-waiting_on
                      stopped    = lv_stopped ) TO rt_hist.
    ENDLOOP.

    " The import itself - by the background actor, so the importing user does not
    " become a recipient of the migration's e-mails.
    APPEND VALUE #( hist_uuid  = new_uuid( )
                    event_at   = zcl_ab_bolt_config=>now( )
                    hist_event = zcl_ab_bolt_config=>gc_event-imported
                    actor      = zcl_ab_bolt_config=>gc_actor-system
                    event_user = sy-uname
                    mig_status = is_read-status-status
                    waiting_on = is_read-status-waiting_on
                    stopped    = is_read-status-stop
                    commit_sha = iv_commit_sha ) TO rt_hist.
  ENDMETHOD.


  METHOD assign_serials.
    DATA lt_used TYPE STANDARD TABLE OF i WITH EMPTY KEY.

    lt_used = VALUE #( FOR ls_known IN gt_known ( CONV i( ls_known-serial_no ) ) ).
    SORT lt_used.
    DELETE ADJACENT DUPLICATES FROM lt_used.
    " 1. The serial Bolt gave the migration, when it is still free here.
    LOOP AT ct_import ASSIGNING FIELD-SYMBOL(<lfs_import>) WHERE log-result = gc_result-imported AND serial > 0.
      IF NOT line_exists( lt_used[ table_line = <lfs_import>-serial ] ).
        <lfs_import>-mig-serial_no = <lfs_import>-serial.
        APPEND <lfs_import>-serial TO lt_used.
      ENDIF.
    ENDLOOP.
    SORT lt_used.
    " 2. Everything else: the next free serial, oldest migration first.
    DATA(lv_next) = COND i( WHEN lt_used IS INITIAL THEN 0 ELSE lt_used[ lines( lt_used ) ] ).
    LOOP AT ct_import ASSIGNING <lfs_import> WHERE log-result = gc_result-imported AND mig-serial_no IS INITIAL.
      lv_next += 1.
      <lfs_import>-mig-serial_no = lv_next.
    ENDLOOP.
    LOOP AT ct_import ASSIGNING <lfs_import> WHERE log-result = gc_result-imported.
      <lfs_import>-log-serial_no = <lfs_import>-mig-serial_no.
      DATA(lv_kept) = xsdbool( <lfs_import>-serial > 0 AND <lfs_import>-serial = <lfs_import>-mig-serial_no ).
      <lfs_import>-log-text = condense( |{ COND string( WHEN lv_kept = abap_true THEN `Serial no. kept from the status file.`
                                                           WHEN <lfs_import>-serial > 0 THEN |Serial no. { <lfs_import>-serial } is taken here - new serial given.|
                                                           ELSE `New serial no. (none in the status file).` ) } { <lfs_import>-log-text }| ).
    ENDLOOP.
  ENDMETHOD.


  METHOD mark_superseded.
    " An imported run is closed when a later run of the same form exists (here or in this import).
    LOOP AT ct_import ASSIGNING FIELD-SYMBOL(<lfs_import>) WHERE log-result = gc_result-imported.
      DATA(lv_form) = <lfs_import>-mig-form_name.
      DATA(lv_run)  = <lfs_import>-mig-run_no.
      DATA(lv_later) = abap_false.
      LOOP AT gt_known TRANSPORTING NO FIELDS WHERE form_name = lv_form AND run_no > lv_run.
        lv_later = abap_true.
        EXIT.
      ENDLOOP.
      IF lv_later = abap_false.
        LOOP AT ct_import TRANSPORTING NO FIELDS WHERE log-result = gc_result-imported AND mig-form_name = lv_form AND mig-run_no > lv_run.
          lv_later = abap_true.
          EXIT.
        ENDLOOP.
      ENDIF.
      IF lv_later = abap_true.
        <lfs_import>-mig-superseded = abap_true.
        <lfs_import>-log-text = |{ <lfs_import>-log-text } Closed: a later run of { lv_form } exists.|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD skip.
    cs_import-log-result = gc_result-skipped.
    cs_import-log-text   = iv_text.
  ENDMETHOD.


  METHOD lock.
    CALL FUNCTION 'ENQUEUE_E_TABLE'
      EXPORTING
        mode_rstable   = 'E'
        tabname        = 'ZABT_BOLT_MIG'
        varkey         = 'BOLT_SERIAL'
        _scope         = '1'
      EXCEPTIONS
        foreign_lock   = 1
        system_failure = 2
        OTHERS         = 3.
    IF sy-subrc <> 0.
      RAISE EXCEPTION NEW zcx_ab_bolt( iv_text = `Another user is committing a selection right now - start the import again in a moment.` ).
    ENDIF.
  ENDMETHOD.


  METHOD unlock.
    CALL FUNCTION 'DEQUEUE_E_TABLE'
      EXPORTING
        mode_rstable = 'E'
        tabname      = 'ZABT_BOLT_MIG'
        varkey       = 'BOLT_SERIAL'
        _scope       = '1'.
  ENDMETHOD.


  METHOD iso_to_ts.
    DATA lv_date TYPE d.
    DATA lv_time TYPE t.
    DATA lv_ts   TYPE timestamp.
    DATA lv_y    TYPE string.
    DATA lv_mo   TYPE string.
    DATA lv_dd   TYPE string.
    DATA lv_h    TYPE string.
    DATA lv_mi   TYPE string.
    DATA lv_s    TYPE string.
    DATA lv_frac TYPE string.

    CLEAR rv_ts.
    DATA(lv_iso) = condense( CONV string( iv_iso ) ).
    FIND FIRST OCCURRENCE OF REGEX '^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(\.[0-9]+)?'
      IN lv_iso
      SUBMATCHES lv_y lv_mo lv_dd lv_h lv_mi lv_s lv_frac.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    lv_date = |{ lv_y }{ lv_mo }{ lv_dd }|.
    lv_time = |{ lv_h }{ lv_mi }{ lv_s }|.
    CONVERT DATE lv_date TIME lv_time INTO TIME STAMP lv_ts TIME ZONE 'UTC'.
    IF sy-subrc > 4.
      RETURN.      " not a valid date or time
    ENDIF.
    rv_ts = lv_ts.
    IF lv_frac IS NOT INITIAL.
      rv_ts = rv_ts + CONV decfloat34( |0{ lv_frac }| ).
    ENDIF.
  ENDMETHOD.


  METHOD read_queued.
    DATA lv_serial TYPE string.
    DATA lv_level  TYPE string.
    DATA lv_info   TYPE string.

    LOOP AT it_entries INTO DATA(ls_entry) WHERE heading = `Queued`.
      FIND FIRST OCCURRENCE OF REGEX '\(serial no\. ([0-9]+)\)' IN ls_entry-text SUBMATCHES lv_serial.
      IF sy-subrc = 0.
        rs_queued-serial_no = CONV i( lv_serial ).
      ENDIF.
      FIND FIRST OCCURRENCE OF REGEX 'by user ([^ ]+) \(serial' IN ls_entry-text SUBMATCHES rs_queued-user.
      FIND FIRST OCCURRENCE OF REGEX 'from SAP system ([^ ]+) client ([0-9]{3})' IN ls_entry-text
        SUBMATCHES rs_queued-sysid rs_queued-client.
      FIND FIRST OCCURRENCE OF REGEX 'Early complexity signal: (LOW|MEDIUM|HIGH) - (.*) \(structural' IN ls_entry-text
        SUBMATCHES lv_level lv_info.
      IF sy-subrc = 0.
        rs_queued-complexity      = to_lower( lv_level ).
        rs_queued-complexity_info = lv_info.
      ENDIF.
      EXIT.
    ENDLOOP.
  ENDMETHOD.


  METHOD event_of_heading.
    " The headings Bolt (and the web app before it) writes for client actions;
    " every other heading is the engineer's.
    DATA(lv_heading) = condense( CONV string( iv_heading ) ).
    rs_event = SWITCH #( lv_heading
      WHEN `Queued`                    THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-committed actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-queued waiting_on = `engineer` )
      WHEN `Manual activity confirmed` THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-confirmed actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-in_progress waiting_on = `engineer` )
      WHEN `Problem reported`          THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-problem actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-open_for_concerns waiting_on = `engineer` )
      WHEN `Question`                  THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-question actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-open_for_concerns waiting_on = `engineer` )
      WHEN `Change requested`          THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-change actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-open_for_concerns waiting_on = `engineer` )
      WHEN `Concern raised`            THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-concern actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-open_for_concerns waiting_on = `engineer` )
      WHEN `Code check failed`         THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-code_failed actor = zcl_ab_bolt_config=>gc_actor-client
                                                     status = zcl_ab_bolt_config=>gc_status-open_for_concerns waiting_on = `engineer` )
      WHEN `Code check passed`         THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-code_ok actor = zcl_ab_bolt_config=>gc_actor-client )
      WHEN `Stop requested`            THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-stopped actor = zcl_ab_bolt_config=>gc_actor-client stop = 1 )
      WHEN `Resumed`                   THEN VALUE #( event = zcl_ab_bolt_config=>gc_event-resumed actor = zcl_ab_bolt_config=>gc_actor-client stop = 2 )
      ELSE                                  VALUE #( event = zcl_ab_bolt_config=>gc_event-status actor = zcl_ab_bolt_config=>gc_actor-engineer ) ).
  ENDMETHOD.


  METHOD run_of.
    DATA lv_run TYPE string.
    rv_run = 1.
    FIND FIRST OCCURRENCE OF REGEX '-r([0-9]+)$' IN iv_branch SUBMATCHES lv_run.
    IF sy-subrc = 0 AND CONV i( lv_run ) > 1.
      rv_run = CONV i( lv_run ).
    ENDIF.
  ENDMETHOD.


  METHOD owns_branch.
    DATA(lv_title)  = condense( CONV string( iv_title ) ).
    DATA(lv_branch) = condense( CONV string( iv_branch ) ).
    DATA(lv_prefix) = condense( CONV string( iv_prefix ) ).
    DATA(lv_run)    = run_of( lv_branch ).
    rv_own = xsdbool( lv_title IS NOT INITIAL AND
                      ( to_lower( lv_title ) = lv_branch
                        OR zcl_ab_bolt_status_file=>branch_name( iv_display_name = lv_title iv_prefix = lv_prefix ) = lv_branch
                        OR zcl_ab_bolt_status_file=>branch_name( iv_display_name = |{ lv_title }-r{ lv_run }| iv_prefix = lv_prefix ) = lv_branch ) ).
  ENDMETHOD.


  METHOD form_of.
    LOOP AT it_items INTO DATA(ls_item) WHERE type = `file`.
      IF matches( val = ls_item-name regex = '[A-Z0-9_]+\.md' ) AND NOT ls_item-name CP 'GLOBAL*'.
        rv_form = substring_before( val = ls_item-name sub = `.md` ).
        RETURN.
      ENDIF.
    ENDLOOP.
    rv_form = condense( CONV string( iv_title ) ).
    DATA(lv_prefix) = |{ to_lower( condense( CONV string( iv_prefix ) ) ) }-|.
    IF strlen( lv_prefix ) > 1 AND strlen( rv_form ) > strlen( lv_prefix )
       AND to_lower( substring( val = rv_form len = strlen( lv_prefix ) ) ) = lv_prefix.
      rv_form = substring( val = rv_form off = strlen( lv_prefix ) ).
    ENDIF.
    rv_form = to_upper( rv_form ).
  ENDMETHOD.


  METHOD kind_of.
    DATA(lv_name) = to_lower( condense( CONV string( iv_name ) ) ).
    rv_kind = COND #( WHEN lv_name CP 'driver_*'    THEN zcl_ab_bolt_config=>gc_kind-driver
                      WHEN lv_name CP 'style_*.xml' THEN zcl_ab_bolt_config=>gc_kind-style
                      WHEN lv_name CP '*.xml'       THEN zcl_ab_bolt_config=>gc_kind-xml
                      WHEN lv_name CP '*.md'        THEN zcl_ab_bolt_config=>gc_kind-snapshot
                      ELSE zcl_ab_bolt_config=>gc_kind-legacy ).
  ENDMETHOD.


  METHOD new_uuid.
    TRY.
        rv_uuid = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error INTO DATA(lx_uuid).
        RAISE EXCEPTION NEW zcx_ab_bolt( iv_text = |No UUID could be created: { lx_uuid->get_text( ) }| ).
    ENDTRY.
  ENDMETHOD.


  METHOD cut.
    rv_text = COND #( WHEN strlen( iv_text ) > iv_len THEN substring( val = iv_text len = iv_len ) ELSE iv_text ).
  ENDMETHOD.

ENDCLASS.
