*&---------------------------------------------------------------------*
*& Report ZABR_BOLT_IMPORT
*&---------------------------------------------------------------------*
*& Bolt - import migrations from GitHub (v2.3.0; any user ID since v2.3.1).
*&
*& Brings every migration branch of the target repository that this system's
*& Bolt does not know yet into the Migrations tab: tickets started with the
*& Bolt Console web app, or committed from another SAP system. Each one gets
*& its serial number (the one in its status file when it is free), status,
*& dates, complexity, one history row per status-file entry and its files.
*& Nothing is written to GitHub; migrations already in Bolt are not touched,
*& except that a missing complexity is added from the Smart Form (v2.4.1).
*&
*& Run it first as a test run (default) and read the list; then run it again
*& without "Test run". ZABR_BOLT_SYNC keeps the imported migrations current.
*&
*& Any user ID may run it (v2.3.1): the Fiori user and the development user
*& (abapGit pull / push) are different IDs. Enter the Fiori user in
*& "Initiator: Fiori user ID" - it becomes the initiator of migrations whose
*& Queued entry names no user of this system, and Bolt e-mails go to it.
*&---------------------------------------------------------------------*
REPORT zabr_bolt_import.

PARAMETERS cb_test AS CHECKBOX DEFAULT abap_true.
PARAMETERS cb_all  AS CHECKBOX DEFAULT abap_false.
PARAMETERS p_owner TYPE syuname DEFAULT sy-uname.
PARAMETERS p_branch TYPE string LOWER CASE DEFAULT `*`.

START-OF-SELECTION.
  DATA gt_log TYPE zcl_ab_bolt_import=>ty_t_log.
  TRY.
      gt_log = NEW zcl_ab_bolt_import( iv_test      = cb_test
                                       iv_all_forms = cb_all
                                       iv_owner     = p_owner
                                       iv_pattern   = p_branch )->run( ).
    CATCH zcx_ab_bolt INTO DATA(gx_error).
      MESSAGE gx_error->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDTRY.

  DATA(gv_done) = REDUCE i( INIT lv_n = 0 FOR ls_line IN gt_log
                            WHERE ( result = zcl_ab_bolt_import=>gc_result-imported
                                    OR result = zcl_ab_bolt_import=>gc_result-to_import )
                            NEXT lv_n = lv_n + 1 ).
  DATA(gv_cplx) = REDUCE i( INIT lv_c = 0 FOR ls_cline IN gt_log
                            WHERE ( result = zcl_ab_bolt_import=>gc_result-cplx_add
                                     OR result = zcl_ab_bolt_import=>gc_result-cplx_test )
                            NEXT lv_c = lv_c + 1 ).
  MESSAGE COND string( WHEN cb_test = abap_true
                       THEN |Test run: { gv_done } migration(s) would be imported, complexity added to { gv_cplx } - nothing was saved.|
                       ELSE |{ gv_done } migration(s) imported, complexity added to { gv_cplx }. See the Migrations tab.| ) TYPE 'S'.

  TRY.
      cl_salv_table=>factory( IMPORTING r_salv_table = DATA(go_alv)
                              CHANGING  t_table      = gt_log ).
      go_alv->get_functions( )->set_all( abap_true ).
      go_alv->get_columns( )->set_optimize( abap_true ).
      DATA(go_columns) = go_alv->get_columns( ).
      go_columns->get_column( `BRANCH` )->set_long_text( `Branch` ).
      go_columns->get_column( `FORM_NAME` )->set_long_text( `Smart Form` ).
      go_columns->get_column( `SERIAL_NO` )->set_long_text( `Serial no.` ).
      go_columns->get_column( `MIG_STATUS` )->set_long_text( `Status` ).
      go_columns->get_column( `ENTRIES` )->set_long_text( `Status entries` ).
      go_columns->get_column( `FILES` )->set_long_text( `Files` ).
      go_columns->get_column( `RESULT` )->set_long_text( `Result` ).
      go_columns->get_column( `TEXT` )->set_long_text( `Details` ).
      go_alv->display( ).
    CATCH cx_salv_msg cx_salv_not_found INTO DATA(gx_alv).
      MESSAGE gx_alv->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
  ENDTRY.
