"! The pre-activation code check: interface parsing (abapGit SFPI format as on
"! the Dangote ticket branches), the wrapper, the F87 list rules, the real
"! SYNTAX-CHECK (BUILD_ISSUES_LOG B22 reproduced), the diff base and the
"! include handling.
CLASS ltcl_code_check DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS interface_xml
      IMPORTING iv_init       TYPE string
                iv_inputs     TYPE string DEFAULT `<FPPARAMETER>IV_CURR</FPPARAMETER>`
      RETURNING VALUE(rv_xml) TYPE string.

    METHODS parse_interface FOR TESTING.
    METHODS wrapper_lines FOR TESTING.
    METHODS listed_parameters FOR TESTING.
    METHODS syntax_ok_and_error FOR TESTING.
    METHODS interface_error_in_initialization FOR TESTING.
    METHODS interface_without_error FOR TESTING.
    METHODS base_of_a_diff FOR TESTING.
    METHODS include_in_its_program FOR TESTING.
    METHODS differences FOR TESTING.
    METHODS headings FOR TESTING.
ENDCLASS.


CLASS ltcl_code_check IMPLEMENTATION.

  METHOD interface_xml.
    rv_xml = `<abapGit><asx:abap><asx:heap>` &&
             `<GLOBAL_DATA>` &&
             `<SFPGDATA><NAME>GV_TEXT</NAME><TYPING>TYPE</TYPING><TYPENAME>STRING</TYPENAME><DEFAULTVAL/><CONSTANT/></SFPGDATA>` &&
             `<SFPGDATA><NAME>GC_FLAG</NAME><TYPING>TYPE</TYPING><TYPENAME>CHAR1</TYPENAME><DEFAULTVAL>'O'</DEFAULTVAL><CONSTANT>X</CONSTANT></SFPGDATA>` &&
             `<SFPGDATA><NAME>GT_ROWS</NAME><TYPING>TYPE</TYPING><TYPENAME>TY_ROWS</TYPENAME><DEFAULTVAL/><CONSTANT/></SFPGDATA>` &&
             `</GLOBAL_DATA>` &&
             `<TYPES><FPCLINE>TYPES: BEGIN OF ty_row,</FPCLINE><FPCLINE>         text TYPE string,</FPCLINE>` &&
             `<FPCLINE>       END OF ty_row.</FPCLINE><FPCLINE>TYPES ty_rows TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.</FPCLINE></TYPES>` &&
             `<FIELDSYMBOLS/>` &&
             `<IMPORT_PARAMETERS>` &&
             `<SFPIOPAR><NAME>/1BCDWB/DOCPARAMS</NAME><TYPING>TYPE</TYPING><TYPENAME>SFPDOCPARAMS</TYPENAME><STANDARD>X</STANDARD></SFPIOPAR>` &&
             `<SFPIOPAR><NAME>IV_CURR</NAME><TYPING>TYPE</TYPING><TYPENAME>WAERS</TYPENAME><OPTIONAL>X</OPTIONAL></SFPIOPAR>` &&
             `</IMPORT_PARAMETERS><EXPORT_PARAMETERS/>` &&
             `<TABLE_PARAMETERS>` &&
             `<SFPIOPAR><NAME>IT_T001</NAME><TYPING>TYPE</TYPING><TYPENAME>T001</TYPENAME></SFPIOPAR>` &&
             `</TABLE_PARAMETERS>` &&
             `<INPUT_PARAMETERS>{ iv_inputs }</INPUT_PARAMETERS>` &&
             `<OUTPUT_PARAMETERS><FPPARAMETER>GV_TEXT</FPPARAMETER><FPPARAMETER>GT_ROWS</FPPARAMETER></OUTPUT_PARAMETERS>` &&
             `<INITIALIZATION>{ iv_init }</INITIALIZATION><FORMS/>` &&
             `</asx:heap></asx:abap></abapGit>`.
    REPLACE `{ iv_inputs }` IN rv_xml WITH iv_inputs.
    REPLACE `{ iv_init }` IN rv_xml WITH iv_init.
  ENDMETHOD.


  METHOD parse_interface.
    DATA(ls_sfpi) = zcl_ab_bolt_code_check=>parse_sfpi( interface_xml(
      `<FPCLINE>gv_text = |[{ iv_curr }]|.</FPCLINE><FPCLINE/><FPCLINE>IF gc_flag &lt;&gt; &apos;X&apos; AND 1 &lt; 2.</FPCLINE><FPCLINE>ENDIF.</FPCLINE>` ) ).

    cl_abap_unit_assert=>assert_equals( act = lines( ls_sfpi-types ) exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_sfpi-globals ) exp = 3 ).
    cl_abap_unit_assert=>assert_true( ls_sfpi-globals[ name = `GC_FLAG` ]-constant ).
    cl_abap_unit_assert=>assert_equals( act = ls_sfpi-globals[ name = `GC_FLAG` ]-defaultval exp = `'O'` ).
    " The standard parameter /1BCDWB/DOCPARAMS is left out; the table parameter is marked.
    cl_abap_unit_assert=>assert_equals( act = lines( ls_sfpi-params ) exp = 2 ).
    cl_abap_unit_assert=>assert_true( ls_sfpi-params[ name = `IT_T001` ]-table ).
    cl_abap_unit_assert=>assert_equals( act = ls_sfpi-inputs exp = VALUE string_table( ( `IV_CURR` ) ) ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_sfpi-outputs ) exp = 2 ).
    " Empty line kept, XML entities resolved.
    cl_abap_unit_assert=>assert_equals( act = lines( ls_sfpi-init ) exp = 4 ).
    cl_abap_unit_assert=>assert_initial( ls_sfpi-init[ 2 ] ).
    cl_abap_unit_assert=>assert_equals( act = ls_sfpi-init[ 3 ] exp = `IF gc_flag <> 'X' AND 1 < 2.` ).
  ENDMETHOD.


  METHOD wrapper_lines.
    DATA(ls_wrapper) = zcl_ab_bolt_code_check=>wrapper( zcl_ab_bolt_code_check=>parse_sfpi( interface_xml(
      `<FPCLINE>CLEAR gv_text.</FPCLINE><FPCLINE>gv_text = iv_curr.</FPCLINE>` ) ) ).

    cl_abap_unit_assert=>assert_equals( act = lines( ls_wrapper-source ) exp = lines( ls_wrapper-origin ) ).
    " A table parameter typed with a structure becomes a table of it; the local table type stays a type.
    cl_abap_unit_assert=>assert_true( xsdbool( line_exists( ls_wrapper-source[ table_line = `DATA it_t001 TYPE STANDARD TABLE OF T001 WITH DEFAULT KEY.` ] ) ) ).
    cl_abap_unit_assert=>assert_true( xsdbool( line_exists( ls_wrapper-source[ table_line = `DATA gt_rows TYPE TY_ROWS.` ] ) ) ).
    cl_abap_unit_assert=>assert_true( xsdbool( line_exists( ls_wrapper-source[ table_line = `CONSTANTS gc_flag TYPE CHAR1 VALUE 'O'.` ] ) ) ).
    " Line 2 of the Initialization is traced back.
    DATA(lv_index) = line_index( ls_wrapper-source[ table_line = `gv_text = iv_curr.` ] ).
    cl_abap_unit_assert=>assert_equals( act = ls_wrapper-origin[ lv_index ]
                                        exp = VALUE zcl_ab_bolt_code_check=>ty_origin( section = `Initialization` line = 2 ) ).
  ENDMETHOD.


  METHOD listed_parameters.
    DATA(lt_findings) = zcl_ab_bolt_code_check=>list_problems( zcl_ab_bolt_code_check=>parse_sfpi( interface_xml(
      iv_init   = `<FPCLINE>CLEAR gv_text.</FPCLINE>`
      iv_inputs = `<FPPARAMETER>IV_CURR</FPPARAMETER><FPPARAMETER>SY-DATUM</FPPARAMETER>` &&
                  `<FPPARAMETER>LS_MKPF-BLDAT</FPPARAMETER><FPPARAMETER>IV_UNKNOWN</FPPARAMETER>` ) ) ).

    cl_abap_unit_assert=>assert_equals( act = lines( lt_findings ) exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = lt_findings[ 1 ]-severity exp = zcl_ab_bolt_code_check=>gc_severity-warning ).
    cl_abap_unit_assert=>assert_char_cp( act = lt_findings[ 1 ]-text exp = 'SY-DATUM*system fields*' ).
    cl_abap_unit_assert=>assert_char_cp( act = lt_findings[ 2 ]-text exp = 'LS_MKPF-BLDAT*list LS_MKPF*' ).
    cl_abap_unit_assert=>assert_equals( act = lt_findings[ 3 ]-severity exp = zcl_ab_bolt_code_check=>gc_severity-error ).
    cl_abap_unit_assert=>assert_char_cp( act = lt_findings[ 3 ]-text exp = 'IV_UNKNOWN*neither*' ).
  ENDMETHOD.


  METHOD syntax_ok_and_error.
    DATA(ls_dir) = VALUE trdir( name = zcl_ab_bolt_code_check=>gc_wrapper subc = '1' fixpt = abap_true uccheck = abap_true ).

    DATA(ls_ok) = zcl_ab_bolt_code_check=>syntax(
      it_source = VALUE #( ( `REPORT zab_bolt_sfpi_check.` ) ( `DATA lv_text TYPE string.` )
                           ( `IF lv_text IS INITIAL.` ) ( `ENDIF.` ) )
      is_dir    = ls_dir ).
    cl_abap_unit_assert=>assert_true( ls_ok-ok ).

    " BUILD_ISSUES_LOG B22: IS INITIAL on a built-in function - the error the client met on 2026-12-04.
    DATA(ls_error) = zcl_ab_bolt_code_check=>syntax(
      it_source = VALUE #( ( `REPORT zab_bolt_sfpi_check.` ) ( `DATA lv_text TYPE string.` )
                           ( `IF condense( lv_text ) IS INITIAL.` ) ( `ENDIF.` ) )
      is_dir    = ls_dir ).
    cl_abap_unit_assert=>assert_false( ls_error-ok ).
    cl_abap_unit_assert=>assert_equals( act = ls_error-line exp = 3 ).
    cl_abap_unit_assert=>assert_not_initial( ls_error-message ).
  ENDMETHOD.


  METHOD interface_error_in_initialization.
    DATA(lt_findings) = zcl_ab_bolt_code_check=>check_interface(
      iv_object = `ZTEST_INT (interface)`
      iv_xml    = interface_xml( `<FPCLINE>CLEAR gv_text.</FPCLINE><FPCLINE>gv_text = lv_no_such_field.</FPCLINE>` ) ).

    cl_abap_unit_assert=>assert_equals( act = lines( lt_findings ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lt_findings[ 1 ]-severity exp = zcl_ab_bolt_code_check=>gc_severity-error ).
    cl_abap_unit_assert=>assert_char_cp( act = lt_findings[ 1 ]-text exp = 'Initialization line 2:*' ).
    cl_abap_unit_assert=>assert_equals( act = lt_findings[ 1 ]-code exp = `gv_text = lv_no_such_field.` ).
  ENDMETHOD.


  METHOD interface_without_error.
    DATA(lt_findings) = zcl_ab_bolt_code_check=>check_interface(
      iv_object = `ZTEST_INT (interface)`
      iv_xml    = interface_xml( `<FPCLINE>gv_text = |[{ iv_curr }]|.</FPCLINE>` &&
                                 `<FPCLINE>LOOP AT it_t001 INTO DATA(ls_t001).</FPCLINE>` &&
                                 `<FPCLINE>  APPEND VALUE #( text = ls_t001-butxt ) TO gt_rows.</FPCLINE>` &&
                                 `<FPCLINE>ENDLOOP.</FPCLINE>` ) ).

    cl_abap_unit_assert=>assert_equals( act = lines( lt_findings ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lt_findings[ 1 ]-severity exp = zcl_ab_bolt_code_check=>gc_severity-ok ).
  ENDMETHOD.


  METHOD base_of_a_diff.
    DATA(lt_new) = VALUE string_table( ( `REPORT ztest.` ) ( `WRITE 'a'.` ) ( `PERFORM adobe. "BOLT` ) ( `WRITE 'b'.` ) ( `WRITE 'c'.` ) ).
    DATA(lv_nl) = cl_abap_char_utilities=>newline.
    DATA(lv_diff) = |--- ZTEST (legacy, as in the system){ lv_nl }+++ ZTEST (with the Adobe form call){ lv_nl }| &&
                    |@@ -1,3 +1,4 @@{ lv_nl } REPORT ztest.{ lv_nl } WRITE 'a'.{ lv_nl }+PERFORM adobe. "BOLT{ lv_nl } WRITE 'b'.{ lv_nl }|.

    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_code_check=>base_of_diff( it_new = lt_new iv_diff = lv_diff )
      exp = VALUE string_table( ( `REPORT ztest.` ) ( `WRITE 'a'.` ) ( `WRITE 'b'.` ) ( `WRITE 'c'.` ) ) ).
  ENDMETHOD.


  METHOD include_in_its_program.
    DATA(ls_inline) = zcl_ab_bolt_code_check=>inline_include(
      it_master  = VALUE #( ( `REPORT zmain.` ) ( `* INCLUDE zinc_f01.` ) ( `  include ZINC_F01 .   " forms` ) ( `START-OF-SELECTION.` ) )
      it_include = VALUE #( ( `FORM a.` ) ( `ENDFORM.` ) )
      iv_include = `ZINC_F01` ).

    cl_abap_unit_assert=>assert_true( ls_inline-found ).
    cl_abap_unit_assert=>assert_equals( act = ls_inline-from exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = ls_inline-count exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = ls_inline-source
                                        exp = VALUE string_table( ( `REPORT zmain.` ) ( `* INCLUDE zinc_f01.` ) ( `FORM a.` )
                                                                  ( `ENDFORM.` ) ( `START-OF-SELECTION.` ) ) ).
  ENDMETHOD.


  METHOD differences.
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_code_check=>first_difference( it_a = VALUE #( ( `A` ) ( `B  ` ) ( `` ) )
                                                      it_b = VALUE #( ( `A` ) ( `B` ) ) )
      exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_code_check=>first_difference( it_a = VALUE #( ( `A` ) ( `B` ) ( `C` ) )
                                                      it_b = VALUE #( ( `A` ) ( `X` ) ( `C` ) ) )
      exp = 2 ).
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_code_check=>first_difference( it_a = VALUE #( ( `A` ) ( `B` ) )
                                                      it_b = VALUE #( ( `A` ) ) )
      exp = 2 ).
  ENDMETHOD.


  METHOD headings.
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_code_check=>heading( VALUE #( errors = 1 ) ) exp = `Code check failed` ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_code_check=>heading( VALUE #( warnings = 2 ) ) exp = `Code check passed` ).
    cl_abap_unit_assert=>assert_char_cp( act = zcl_ab_bolt_code_check=>report( VALUE #( ) ) exp = '*Nothing to check yet*' ).
  ENDMETHOD.

ENDCLASS.
