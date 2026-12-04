"! The import rules, checked against real status files of the Dangote repository
"! (vernasofttechie-yfi_banktransfer from Bolt with Fiori, vernasofttechie-zcgsdinvoice
"! from the web app, the test branch vernasofttechie-ctxtest).
CLASS ltcl_import DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS iso_time_stamp FOR TESTING.
    METHODS queued_entry_of_bolt FOR TESTING.
    METHODS queued_entry_of_web_app FOR TESTING.
    METHODS client_and_engineer_events FOR TESTING.
    METHODS run_number FOR TESTING.
    METHODS branch_ownership FOR TESTING.
    METHODS form_name FOR TESTING.
    METHODS file_kinds FOR TESTING.
ENDCLASS.


CLASS ltcl_import IMPLEMENTATION.

  METHOD iso_time_stamp.
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>iso_to_ts( `2026-11-23T16:05:11.535Z` )
                                        exp = CONV timestampl( '20261123160511.535' ) ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>iso_to_ts( `2026-10-01T06:10:00Z` )
                                        exp = CONV timestampl( '20261001061000' ) ).
    cl_abap_unit_assert=>assert_initial( zcl_ab_bolt_import=>iso_to_ts( `not a date` ) ).
    cl_abap_unit_assert=>assert_initial( zcl_ab_bolt_import=>iso_to_ts( `` ) ).
  ENDMETHOD.


  METHOD queued_entry_of_bolt.
    DATA(lv_nl) = cl_abap_char_utilities=>newline.
    DATA(lt_entries) = VALUE zcl_ab_bolt_status_file=>ty_t_entry(
      ( at = `2026-11-23T16:05:11.535Z` heading = `Queued`
        text = |Migration submitted with 5 reference file(s).{ lv_nl }{ lv_nl }| &&
               |Sent by Bolt with Fiori from SAP system DCD client 400 by user C.SSP (serial no. 2).{ lv_nl }| &&
               |Early complexity signal: HIGH - 6 window(s), 3 table/loop section(s), 5 condition(s), 2 language(s), | &&
               |1 embedded code node(s), 26 interface parameter(s). (structural read of the layout only - not the full risk score).| )
      ( at = `2026-11-25T18:12:46.240Z` heading = `Picked up` text = `Window-7 picked this migration up.` ) ).
    DATA(ls_queued) = zcl_ab_bolt_import=>read_queued( lt_entries ).
    cl_abap_unit_assert=>assert_equals( act = ls_queued-serial_no exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = ls_queued-user exp = `C.SSP` ).
    cl_abap_unit_assert=>assert_equals( act = ls_queued-sysid exp = `DCD` ).
    cl_abap_unit_assert=>assert_equals( act = ls_queued-client exp = `400` ).
    cl_abap_unit_assert=>assert_equals( act = ls_queued-complexity exp = `high` ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_queued-complexity_info
      exp = `6 window(s), 3 table/loop section(s), 5 condition(s), 2 language(s), 1 embedded code node(s), 26 interface parameter(s).` ).
  ENDMETHOD.


  METHOD queued_entry_of_web_app.
    DATA(ls_queued) = zcl_ab_bolt_import=>read_queued( VALUE #(
      ( at = `2026-09-30T13:11:12.718Z` heading = `Queued` text = `Migration submitted with 2 reference file(s).` ) ) ).
    cl_abap_unit_assert=>assert_initial( ls_queued ).
  ENDMETHOD.


  METHOD client_and_engineer_events.
    DATA(ls_event) = zcl_ab_bolt_import=>event_of_heading( `Manual activity confirmed` ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-event exp = zcl_ab_bolt_config=>gc_event-confirmed ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-actor exp = zcl_ab_bolt_config=>gc_actor-client ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-status exp = zcl_ab_bolt_config=>gc_status-in_progress ).

    ls_event = zcl_ab_bolt_import=>event_of_heading( `Concern raised` ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-event exp = zcl_ab_bolt_config=>gc_event-concern ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-status exp = zcl_ab_bolt_config=>gc_status-open_for_concerns ).

    ls_event = zcl_ab_bolt_import=>event_of_heading( `Code check failed` ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-event exp = zcl_ab_bolt_config=>gc_event-code_failed ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-actor exp = zcl_ab_bolt_config=>gc_actor-client ).

    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>event_of_heading( `Stop requested` )-stop exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>event_of_heading( `Resumed` )-stop exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>event_of_heading( `Queued` )-event
                                        exp = zcl_ab_bolt_config=>gc_event-committed ).

    ls_event = zcl_ab_bolt_import=>event_of_heading( `Picked up - version 1 exactly as your current form` ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-event exp = zcl_ab_bolt_config=>gc_event-status ).
    cl_abap_unit_assert=>assert_equals( act = ls_event-actor exp = zcl_ab_bolt_config=>gc_actor-engineer ).
    cl_abap_unit_assert=>assert_initial( ls_event-status ).
  ENDMETHOD.


  METHOD run_number.
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>run_of( `vernasofttechie-yfi_banktransfer` ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>run_of( `vernasofttechie-yfi_banktransfer-r2` ) exp = 2 ).
  ENDMETHOD.


  METHOD branch_ownership.
    " Bolt with Fiori: title = form name.
    cl_abap_unit_assert=>assert_true( zcl_ab_bolt_import=>owns_branch( iv_title  = `YFI_BANKTRANSFER`
                                                                         iv_branch = `vernasofttechie-yfi_banktransfer`
                                                                         iv_prefix = `vernasofttechie` ) ).
    " Re-process run.
    cl_abap_unit_assert=>assert_true( zcl_ab_bolt_import=>owns_branch( iv_title  = `YFI_BANKTRANSFER`
                                                                         iv_branch = `vernasofttechie-yfi_banktransfer-r2`
                                                                         iv_prefix = `vernasofttechie` ) ).
    " Web app: title = branch name; lower-case display name.
    cl_abap_unit_assert=>assert_true( zcl_ab_bolt_import=>owns_branch( iv_title  = `vernasofttechie-zcgsdinvoice`
                                                                         iv_branch = `vernasofttechie-zcgsdinvoice`
                                                                         iv_prefix = `vernasofttechie` ) ).
    cl_abap_unit_assert=>assert_true( zcl_ab_bolt_import=>owns_branch( iv_title  = `zfing_cust_act_sum`
                                                                         iv_branch = `vernasofttechie-zfing_cust_act_sum`
                                                                         iv_prefix = `vernasofttechie` ) ).
    " Test branch carrying a copy of another branch's status file.
    cl_abap_unit_assert=>assert_false( zcl_ab_bolt_import=>owns_branch( iv_title  = `vernasofttechie-zcgsdinvoice`
                                                                          iv_branch = `vernasofttechie-ctxtest`
                                                                          iv_prefix = `vernasofttechie` ) ).
  ENDMETHOD.


  METHOD form_name.
    " The legacy-grab snapshot wins (the web-app title was the branch name).
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_import=>form_of( iv_title  = `vernasofttechie-zcgsdinvoice`
                                         iv_prefix = `vernasofttechie`
                                         it_items  = VALUE #( ( name = `ZCGSD_INVOICE.md` type = `file` )
                                                              ( name = `zcgsd_invoice.xml` type = `file` ) ) )
      exp = `ZCGSD_INVOICE` ).
    " No snapshot: the title without the prefix.
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_import=>form_of( iv_title = `vernasofttechie-zmm_po_demo` iv_prefix = `vernasofttechie` it_items = VALUE #( ) )
      exp = `ZMM_PO_DEMO` ).
    cl_abap_unit_assert=>assert_equals(
      act = zcl_ab_bolt_import=>form_of( iv_title = `YCREDITNOTEFORM` iv_prefix = `vernasofttechie`
                                         it_items = VALUE #( ( name = `driver_YRLB_INVOICE.txt` type = `file` ) ) )
      exp = `YCREDITNOTEFORM` ).
  ENDMETHOD.


  METHOD file_kinds.
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>kind_of( `YFI_BANKTRANSFER.md` )
                                        exp = zcl_ab_bolt_config=>gc_kind-snapshot ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>kind_of( `yfi_banktransfer.xml` )
                                        exp = zcl_ab_bolt_config=>gc_kind-xml ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>kind_of( `style_yfi_banktransfer1.xml` )
                                        exp = zcl_ab_bolt_config=>gc_kind-style ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>kind_of( `driver_YFI_BANKTRANSFER.txt` )
                                        exp = zcl_ab_bolt_config=>gc_kind-driver ).
    cl_abap_unit_assert=>assert_equals( act = zcl_ab_bolt_import=>kind_of( `legacy_print.pdf` )
                                        exp = zcl_ab_bolt_config=>gc_kind-legacy ).
  ENDMETHOD.

ENDCLASS.
