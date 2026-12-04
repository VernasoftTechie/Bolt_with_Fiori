*&---------------------------------------------------------------------*
*& Report ZABR_BOLT_DRIVER_INDEX
*&---------------------------------------------------------------------*
*& Bolt - builds the Smart Form driver index of THIS system.
*&
*& The legacy grab's slow step: read every custom program once and note
*& which Smart Forms it calls near SSF_FUNCTION_MODULE_NAME (the same
*& +/-20-line window rule as ZSF2AF_R_LEGACY_GRAB). Stored in
*& ZABT_BOLT_DRVIX so one form's grab from the Fiori app stays fast and the
*& Smart Forms tab can show driver programs. The NACE driver (TNAPR) is always
*& used anyway; this index adds drivers that NACE does not name.
*&
*& Run it once after installation, then daily in background
*& (job Z_AB_DA_BOLT_DRIVER_INDEX, see docs/04_installation.md).
*& Prefixes default to the Setup page's "Smart Form name prefixes".
*&
*& v2.5.0: the same run keeps the complexity of every form for the Smart Forms
*& tab (ZABT_BOLT_FCPLX): new forms and forms changed since the last run are
*& calculated, the others are kept. "Recalculate all complexity" redoes every
*& form. The first run calculates all forms - run it in background.
*&---------------------------------------------------------------------*
REPORT zabr_bolt_driver_index.

PARAMETERS p_pref1 TYPE c LENGTH 10.
PARAMETERS p_pref2 TYPE c LENGTH 10.
PARAMETERS cb_test AS CHECKBOX DEFAULT abap_false.
PARAMETERS cb_cplx AS CHECKBOX DEFAULT abap_false.

INITIALIZATION.
  " A setup row that does not exist yet gives the default prefixes Z and Y.
  zcl_ab_bolt_config=>prefixes( EXPORTING is_setup   = zcl_ab_bolt_config=>get_setup( )
                                IMPORTING ev_prefix1 = DATA(gv_p1)
                                          ev_prefix2 = DATA(gv_p2) ).
  p_pref1 = gv_p1.
  p_pref2 = gv_p2.

START-OF-SELECTION.
  DATA gt_db  TYPE STANDARD TABLE OF zabt_bolt_drvix WITH EMPTY KEY.
  DATA gv_now TYPE timestampl.

  DATA(gv_prefix1) = to_upper( condense( CONV string( p_pref1 ) ) ).
  DATA(gv_prefix2) = to_upper( condense( CONV string( p_pref2 ) ) ).
  DATA(gt_catalog) = zcl_ab_bolt_form_catalog=>list( iv_prefix1 = gv_prefix1
                                                      iv_prefix2 = gv_prefix2 ).
  DATA(gt_forms) = VALUE string_table( FOR ls_form IN gt_catalog ( CONV string( ls_form-form_name ) ) ).
  WRITE: / |{ lines( gt_forms ) } custom Smart Form(s) on { sy-sysid }.|.
  IF gt_forms IS INITIAL.
    RETURN.
  ENDIF.

  DATA(go_grab) = NEW zcl_ab_bolt_legacy_grab( iv_prefix1 = gv_prefix1
                                               iv_prefix2 = gv_prefix2 ).
  DATA(gt_idx) = go_grab->build_driver_index( gt_forms ).
  LOOP AT go_grab->get_log( ) INTO DATA(gv_log).
    WRITE: / gv_log.
  ENDLOOP.

  GET TIME STAMP FIELD gv_now.
  gt_db = VALUE #( FOR ls_idx IN gt_idx ( form_name  = ls_idx-formname
                                          prog_name  = ls_idx-progname
                                          indexed_at = gv_now ) ).
  SORT gt_db BY form_name prog_name.
  DELETE ADJACENT DUPLICATES FROM gt_db COMPARING form_name prog_name.

  WRITE: / |{ lines( gt_db ) } form/driver candidate pair(s) found.|.
  LOOP AT gt_db INTO DATA(gs_db).
    WRITE: / |  { gs_db-form_name } <- { gs_db-prog_name }|.
  ENDLOOP.

  IF cb_test = abap_false.
    DELETE FROM zabt_bolt_drvix.
    MODIFY zabt_bolt_drvix FROM TABLE @gt_db.
    COMMIT WORK.
    WRITE: / `Driver index saved.`.
  ELSE.
    WRITE: / `Test run - driver index not saved.`.
  ENDIF.

  " v2.5.0: complexity of every form for the Smart Forms tab - after the index is
  " saved, so a form that cannot be exported never costs the driver index.
  SKIP.
  DATA(gs_cplx) = zcl_ab_bolt_complexity=>refresh( it_forms = gt_catalog
                                                   iv_all   = cb_cplx
                                                   iv_test  = cb_test ).
  LOOP AT gs_cplx-log INTO DATA(gv_cplx_log).
    WRITE: / |  { gv_cplx_log }|.
  ENDLOOP.
  WRITE: / |Complexity: { gs_cplx-forms } form(s) - { gs_cplx-calculated } calculated, { gs_cplx-unchanged } unchanged, | &&
           |{ gs_cplx-failed } not exportable, { gs_cplx-removed } removed.|.
  IF cb_test = abap_false.
    COMMIT WORK.
    WRITE: / `Complexity saved.`.
  ELSE.
    WRITE: / `Test run - complexity not saved.`.
  ENDIF.
