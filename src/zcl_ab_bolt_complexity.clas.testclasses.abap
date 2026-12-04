"! Stored complexity is current only for the form's last change (v2.5.0).
CLASS ltcl_complexity DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS current_for_same_change FOR TESTING.
    METHODS stale_after_a_change FOR TESTING.
    METHODS stale_without_level FOR TESTING.
ENDCLASS.


CLASS ltcl_complexity IMPLEMENTATION.

  METHOD current_for_same_change.
    DATA(ls_row)  = VALUE zabt_bolt_fcplx( form_name = 'ZTEST_FORM' complexity = 'high'
                                           form_chg_date = '20261204' form_chg_time = '101500' ).
    DATA(ls_form) = VALUE zcl_ab_bolt_form_catalog=>ty_form( form_name = 'ZTEST_FORM'
                                                             changed_on = '20261204' changed_at = '101500' ).
    cl_abap_unit_assert=>assert_true( zcl_ab_bolt_complexity=>is_current( is_row = ls_row is_form = ls_form ) ).
  ENDMETHOD.


  METHOD stale_after_a_change.
    DATA(ls_row)  = VALUE zabt_bolt_fcplx( form_name = 'ZTEST_FORM' complexity = 'low'
                                           form_chg_date = '20261204' form_chg_time = '101500' ).
    DATA(ls_form) = VALUE zcl_ab_bolt_form_catalog=>ty_form( form_name = 'ZTEST_FORM'
                                                             changed_on = '20261204' changed_at = '141000' ).
    cl_abap_unit_assert=>assert_false( zcl_ab_bolt_complexity=>is_current( is_row = ls_row is_form = ls_form ) ).
  ENDMETHOD.


  METHOD stale_without_level.
    DATA(ls_row)  = VALUE zabt_bolt_fcplx( form_name = 'ZTEST_FORM'
                                           form_chg_date = '20261204' form_chg_time = '101500' ).
    DATA(ls_form) = VALUE zcl_ab_bolt_form_catalog=>ty_form( form_name = 'ZTEST_FORM'
                                                             changed_on = '20261204' changed_at = '101500' ).
    cl_abap_unit_assert=>assert_false( zcl_ab_bolt_complexity=>is_current( is_row = ls_row is_form = ls_form ) ).
  ENDMETHOD.

ENDCLASS.
