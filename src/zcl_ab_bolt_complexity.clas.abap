"! <p class="shorttext synchronized">Bolt - Smart Form complexity store (Smart Forms tab)</p>
"! v2.5.0: the complexity signal of every custom Smart Form, kept in
"! ZABT_BOLT_FCPLX so the Smart Forms tab shows it without exporting a single
"! form while the user waits. The signal is the one of the Commit
"! (ZCL_AB_BOLT_FORM_EXPORT=>complexity on the form's own XML) - no GitHub, no
"! legacy documents. Refreshed by the daily job ZABR_BOLT_DRIVER_INDEX: a form
"! is calculated again only when it is new or was changed since (STXFADM last
"! change date and time), so after the first run a day touches few forms.
CLASS zcl_ab_bolt_complexity DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES ty_t_row TYPE SORTED TABLE OF zabt_bolt_fcplx WITH UNIQUE KEY form_name.

    TYPES:
      BEGIN OF ty_stats,
        forms      TYPE i,
        calculated TYPE i,
        unchanged  TYPE i,
        failed     TYPE i,
        removed    TYPE i,
        log        TYPE string_table,
      END OF ty_stats.

    "! Calculates new and changed forms (every form with iv_all) and removes the
    "! rows of forms no longer in the list. Writes unless iv_test; the caller commits.
    CLASS-METHODS refresh
      IMPORTING it_forms        TYPE zcl_ab_bolt_form_catalog=>ty_t_form
                iv_all          TYPE abap_bool DEFAULT abap_false
                iv_test         TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rs_stats) TYPE ty_stats.

    "! True when the stored row belongs to the form's last change.
    CLASS-METHODS is_current
      IMPORTING is_row            TYPE zabt_bolt_fcplx
                is_form           TYPE zcl_ab_bolt_form_catalog=>ty_form
      RETURNING VALUE(rv_current) TYPE abap_bool.

    CLASS-METHODS read_all
      RETURNING VALUE(rt_rows) TYPE ty_t_row.

  PROTECTED SECTION.
  PRIVATE SECTION.
ENDCLASS.



CLASS zcl_ab_bolt_complexity IMPLEMENTATION.

  METHOD read_all.
    SELECT * FROM zabt_bolt_fcplx
      ORDER BY form_name
      INTO TABLE @rt_rows.
  ENDMETHOD.


  METHOD is_current.
    rv_current = xsdbool( is_row-complexity IS NOT INITIAL
                          AND is_row-form_chg_date = is_form-changed_on
                          AND is_row-form_chg_time = is_form-changed_at ).
  ENDMETHOD.


  METHOD refresh.
    DATA lt_save   TYPE STANDARD TABLE OF zabt_bolt_fcplx WITH EMPTY KEY.
    DATA lt_remove TYPE STANDARD TABLE OF zabt_bolt_fcplx WITH EMPTY KEY.
    DATA ls_signal TYPE zcl_ab_bolt_form_export=>ty_signal.

    DATA(lt_stored) = read_all( ).
    DATA(lv_now)    = zcl_ab_bolt_config=>now( ).
    rs_stats-forms  = lines( it_forms ).

    LOOP AT it_forms INTO DATA(ls_form).
      READ TABLE lt_stored INTO DATA(ls_row) WITH TABLE KEY form_name = ls_form-form_name.
      IF sy-subrc = 0 AND iv_all = abap_false AND is_current( is_row = ls_row is_form = ls_form ) = abap_true.
        rs_stats-unchanged += 1.
        CONTINUE.
      ENDIF.
      ls_signal = zcl_ab_bolt_form_export=>complexity_of_form( CONV string( ls_form-form_name ) ).
      IF ls_signal-ok = abap_false.
        rs_stats-failed += 1.
        APPEND |{ ls_form-form_name }: could not be exported - no complexity.| TO rs_stats-log.
        CONTINUE.
      ENDIF.
      APPEND VALUE #( form_name       = ls_form-form_name
                      complexity      = ls_signal-level
                      complexity_info = ls_signal-headline
                      form_chg_date   = ls_form-changed_on
                      form_chg_time   = ls_form-changed_at
                      calc_at         = lv_now
                      calc_by         = sy-uname ) TO lt_save.
      rs_stats-calculated += 1.
      APPEND |{ ls_form-form_name }: { to_upper( ls_signal-level ) } - { ls_signal-headline }| TO rs_stats-log.
    ENDLOOP.

    " Forms deleted on this system (or outside the prefixes now) leave the table.
    LOOP AT lt_stored INTO DATA(ls_stored).
      IF NOT line_exists( it_forms[ form_name = ls_stored-form_name ] ).
        APPEND ls_stored TO lt_remove.
      ENDIF.
    ENDLOOP.
    rs_stats-removed = lines( lt_remove ).

    IF iv_test = abap_true.
      RETURN.
    ENDIF.
    IF lt_save IS NOT INITIAL.
      MODIFY zabt_bolt_fcplx FROM TABLE @lt_save.
    ENDIF.
    IF lt_remove IS NOT INITIAL.
      DELETE zabt_bolt_fcplx FROM TABLE @lt_remove.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
