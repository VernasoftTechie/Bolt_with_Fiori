"! <p class="shorttext synchronized">Bolt - e-mail the users of a migration about updates</p>
"! When Vernasoft writes a new entry into a migration's status file, Bolt reads it
"! (Fiori page refresh or the job ZABR_BOLT_SYNC) and e-mails the users of that
"! migration: the user who committed it (CREATED_BY) and every user who confirmed,
"! asked, reported a problem or raised a concern on it (ZABT_BOLT_HIST-EVENT_USER).
"!
"! - QUEUE is called in the interaction phase (apply_read of the migration BO), only for
"!   a status-file change that Bolt did not write itself (no client event).
"! - FLUSH sends in the save phase (saver of the migration BO, "with additional save"),
"!   one e-mail per update, through SAPconnect (SCOT) to the SU01 e-mail addresses.
"!   A mail problem never blocks saving the status.
"! - The other way round, QUEUE_CLIENT: when a user answers in Bolt (confirm, problem,
"!   question, change request, concern), the Vernasoft e-mail addresses maintained on the
"!   Setup page (ZABT_BOLT_SETUP-NOTIFY_EMAILS) get the text and the attached files.
"! - TVARVC parameter ZAB_BOLT_NOTIFY_OFF = X switches the e-mails off.
"! No communication text is stored in SAP: the texts come from the status file just read
"! or from the answer just sent.
CLASS zcl_ab_bolt_notify DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_s_note,
        mig_uuid   TYPE zabt_bolt_mig-mig_uuid,
        form_name  TYPE zabt_bolt_mig-form_name,
        form_descr TYPE zabt_bolt_mig-form_descr,
        created_by TYPE syuname,
        status     TYPE string,
        waiting_on TYPE string,
        note       TYPE string,
        entries    TYPE zcl_ab_bolt_status_file=>ty_t_entry,
      END OF ty_s_note.
    " standard tables, made unique with SORT + DELETE ADJACENT DUPLICATES (company standard: no INSERT)
    TYPES ty_t_user TYPE STANDARD TABLE OF syuname WITH EMPTY KEY.
    TYPES ty_t_mail TYPE STANDARD TABLE OF ad_smtpadr WITH EMPTY KEY.
    TYPES:
      BEGIN OF ty_s_answer,
        form_name  TYPE zabt_bolt_mig-form_name,
        form_descr TYPE zabt_bolt_mig-form_descr,
        branch     TYPE zabt_bolt_mig-branch_name,
        kind       TYPE string,
        text       TYPE string,
        user       TYPE syuname,
        files      TYPE zcl_ab_bolt_mig_svc=>ty_t_upload,
      END OF ty_s_answer.

    CONSTANTS gc_switch_off TYPE rvari_vnam VALUE 'ZAB_BOLT_NOTIFY_OFF'.
    "! Attachments above this total size (bytes) are left out of the e-mail (they are on GitHub).
    CONSTANTS gc_max_attach TYPE i VALUE 10000000.

    "! Interaction phase: remember an update to e-mail at save.
    CLASS-METHODS queue
      IMPORTING is_note TYPE ty_s_note.

    "! Interaction phase: remember a client answer for the Vernasoft addresses.
    CLASS-METHODS queue_client
      IMPORTING is_answer TYPE ty_s_answer.

    "! The Vernasoft addresses of the Setup page (comma, semicolon or blank separated).
    CLASS-METHODS vernasoft_addresses
      RETURNING VALUE(rt_mail) TYPE ty_t_mail.

    "! HTML body of the e-mail to Vernasoft (public for ZABR_BOLT_SELFTEST).
    CLASS-METHODS answer_body
      IMPORTING is_answer      TYPE ty_s_answer
      RETURNING VALUE(rv_html) TYPE string.

    "! Sends a client answer with its files now; returns an error text or empty.
    CLASS-METHODS send_answer
      IMPORTING is_answer       TYPE ty_s_answer
                it_mail         TYPE ty_t_mail
      RETURNING VALUE(rv_error) TYPE string.

    "! Save phase: send one e-mail per queued update; the queue is emptied.
    CLASS-METHODS flush.

    "! Cleanup (rollback / after save): forget queued updates.
    CLASS-METHODS clear.

    "! The entries newer than the last status read (at > iv_since); the last entry
    "! when none is newer (a header-only change). At most the 5 newest.
    CLASS-METHODS new_entries
      IMPORTING it_entries        TYPE zcl_ab_bolt_status_file=>ty_t_entry
                iv_since          TYPE string
      RETURNING VALUE(rt_entries) TYPE zcl_ab_bolt_status_file=>ty_t_entry.

    "! The initiator plus every client user in the migration's history.
    CLASS-METHODS recipients
      IMPORTING iv_mig_uuid     TYPE zabt_bolt_mig-mig_uuid
                iv_created_by   TYPE syuname
      RETURNING VALUE(rt_users) TYPE ty_t_user.

    "! SU01 e-mail addresses of the users (users without one are skipped).
    CLASS-METHODS mail_addresses
      IMPORTING it_users       TYPE ty_t_user
      RETURNING VALUE(rt_mail) TYPE ty_t_mail.

    CLASS-METHODS subject
      IMPORTING is_note           TYPE ty_s_note
      RETURNING VALUE(rv_subject) TYPE string.

    "! HTML body of the e-mail (public for ZABR_BOLT_SELFTEST).
    CLASS-METHODS body
      IMPORTING is_note        TYPE ty_s_note
      RETURNING VALUE(rv_html) TYPE string.

    "! Sends one e-mail now (save phase or a report); returns an error text or empty.
    CLASS-METHODS send
      IMPORTING is_note         TYPE ty_s_note
                it_mail         TYPE ty_t_mail
      RETURNING VALUE(rv_error) TYPE string.

  PRIVATE SECTION.
    CLASS-DATA gt_queue   TYPE STANDARD TABLE OF ty_s_note WITH EMPTY KEY.
    CLASS-DATA gt_answers TYPE STANDARD TABLE OF ty_s_answer WITH EMPTY KEY.

    CLASS-METHODS kind_text
      IMPORTING iv_kind        TYPE string
      RETURNING VALUE(rv_text) TYPE string.

    CLASS-METHODS user_name
      IMPORTING iv_user        TYPE syuname
      RETURNING VALUE(rv_name) TYPE string.

    CLASS-METHODS switched_off
      RETURNING VALUE(rv_off) TYPE abap_bool.

    CLASS-METHODS html
      IMPORTING iv_text        TYPE string
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS waiting_text
      IMPORTING iv_waiting_on  TYPE string
      RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.



CLASS zcl_ab_bolt_notify IMPLEMENTATION.

  METHOD queue.
    APPEND is_note TO gt_queue.
  ENDMETHOD.


  METHOD queue_client.
    APPEND is_answer TO gt_answers.
  ENDMETHOD.


  METHOD flush.
    DATA(lt_queue)   = gt_queue.
    DATA(lt_answers) = gt_answers.
    CLEAR: gt_queue, gt_answers.
    IF ( lt_queue IS INITIAL AND lt_answers IS INITIAL ) OR switched_off( ) = abap_true.
      RETURN.
    ENDIF.
    " Client answers -> the Vernasoft addresses of the Setup page (with the attached files)
    IF lt_answers IS NOT INITIAL.
      DATA(lt_vernasoft) = vernasoft_addresses( ).
      IF lt_vernasoft IS NOT INITIAL.
        LOOP AT lt_answers INTO DATA(ls_answer).
          send_answer( is_answer = ls_answer it_mail = lt_vernasoft ).
        ENDLOOP.
      ENDIF.
    ENDIF.
    " Vernasoft updates -> the users of the migration
    LOOP AT lt_queue INTO DATA(ls_note).
      DATA(lt_mail) = mail_addresses( recipients( iv_mig_uuid   = ls_note-mig_uuid
                                                  iv_created_by = ls_note-created_by ) ).
      IF lt_mail IS INITIAL.
        CONTINUE.
      ENDIF.
      " A mail problem must never block saving the status: the error is dropped here
      " (SAPconnect shows failed sends in SOST).
      send( is_note = ls_note it_mail = lt_mail ).
    ENDLOOP.
  ENDMETHOD.


  METHOD clear.
    CLEAR: gt_queue, gt_answers.
  ENDMETHOD.


  METHOD vernasoft_addresses.
    SELECT SINGLE notify_emails FROM zabt_bolt_setup
      WHERE setup_id = @zcl_ab_bolt_config=>gc_setup_id
      INTO @DATA(lv_list).
    DATA(lv_text) = translate( val = CONV string( lv_list ) from = `;,` to = `  ` ).
    SPLIT lv_text AT space INTO TABLE DATA(lt_parts).
    LOOP AT lt_parts INTO DATA(lv_part).
      lv_part = to_lower( condense( lv_part ) ).
      IF lv_part CS `@`.
        rt_mail = VALUE #( BASE rt_mail ( CONV ad_smtpadr( lv_part ) ) ).
      ENDIF.
    ENDLOOP.
    SORT rt_mail.
    DELETE ADJACENT DUPLICATES FROM rt_mail.
  ENDMETHOD.


  METHOD answer_body.
    DATA(lv_files) = REDUCE string( INIT lv_list = `` FOR ls_file IN is_answer-files
                                    NEXT lv_list = |{ lv_list }<li>{ html( ls_file-name ) }</li>| ).
    rv_html = |<html><body style="font-family:Arial,sans-serif;font-size:13px;color:#14233A">| &&
              |<p><b>{ html( kind_text( is_answer-kind ) ) }</b> on <b>{ html( CONV #( is_answer-form_name ) ) }</b>| &&
              |{ COND string( WHEN is_answer-form_descr IS NOT INITIAL THEN | ({ html( CONV #( is_answer-form_descr ) ) })| ) }</p>| &&
              |<table cellpadding="4" style="border-collapse:collapse;font-size:13px">| &&
              |<tr><td style="color:#4A5A6E">From</td><td>{ html( user_name( is_answer-user ) ) } ({ is_answer-user }), | &&
              |system { sy-sysid } client { sy-mandt }</td></tr>| &&
              |<tr><td style="color:#4A5A6E">Branch</td><td>{ html( CONV #( is_answer-branch ) ) }</td></tr>| &&
              |</table>| &&
              |<hr style="border:0;border-top:1px solid #D3DCE7">| &&
              |<div>{ html( COND string( WHEN is_answer-text IS INITIAL THEN `(no text)` ELSE is_answer-text ) ) }</div>| &&
              |{ COND string( WHEN lv_files IS NOT INITIAL
                              THEN |<p style="color:#4A5A6E">Attached (also on the branch):</p><ul>{ lv_files }</ul>| ) }| &&
              |<p style="color:#8A97A8;font-size:11px">Automatic message from Bolt. The answer is also in the status file | &&
              |of the branch.</p></body></html>|.
  ENDMETHOD.


  METHOD send_answer.
    TRY.
        DATA(lv_subject) = |Bolt: { is_answer-form_name } - { kind_text( is_answer-kind ) } from { is_answer-user }|.
        DATA(lo_document) = cl_document_bcs=>create_document(
                              i_type    = 'HTM'
                              i_text    = cl_document_bcs=>string_to_soli( answer_body( is_answer ) )
                              i_subject = CONV so_obj_des( lv_subject ) ).
        " The attached files (screenshots, documents), as long as they stay below the size limit
        DATA lv_total TYPE i.
        LOOP AT is_answer-files INTO DATA(ls_file).
          DATA(lv_base64) = ls_file-content.
          IF lv_base64 CS `base64,`.
            lv_base64 = substring_after( val = lv_base64 sub = `base64,` ).
          ENDIF.
          DATA(lv_content) = cl_http_utility=>decode_x_base64( lv_base64 ).
          lv_total = lv_total + xstrlen( lv_content ).
          IF lv_content IS INITIAL OR lv_total > gc_max_attach.
            CONTINUE.
          ENDIF.
          " type = a 3-letter extension (PNG, PDF, JPG, TXT...), else BIN; the full file name goes into
          " the &SO_FILENAME= header, so JPEG / XLSX / DOCX keep their real names
          DATA(lv_ext) = to_upper( COND string( WHEN ls_file-name CS `.`
                                               THEN substring_after( val = ls_file-name sub = `.` occ = -1 ) ) ).
          lo_document->add_attachment( i_attachment_type    = CONV soodk-objtp( COND string( WHEN strlen( lv_ext ) = 3 THEN lv_ext ELSE `BIN` ) )
                                       i_attachment_subject = CONV so_obj_des( ls_file-name )
                                       i_attachment_size    = CONV sood-objlen( xstrlen( lv_content ) )
                                       i_att_content_hex    = cl_bcs_convert=>xstring_to_solix( lv_content )
                                       i_attachment_header  = VALUE soli_tab( ( line = |&SO_FILENAME={ ls_file-name }| ) ) ).
        ENDLOOP.
        DATA(lo_request) = cl_bcs=>create_persistent( ).
        lo_request->set_message_subject( ip_subject = lv_subject ).
        lo_request->set_document( lo_document ).
        LOOP AT it_mail INTO DATA(lv_mail).
          lo_request->add_recipient( cl_cam_address_bcs=>create_internet_address( lv_mail ) ).
        ENDLOOP.
        lo_request->set_send_immediately( abap_true ).
        lo_request->send( ).
      CATCH cx_bcs INTO DATA(lx_bcs).
        rv_error = lx_bcs->get_text( ).
    ENDTRY.
  ENDMETHOD.


  METHOD kind_text.
    rv_text = SWITCH #( iv_kind
                        WHEN `confirm`  THEN `Manual step confirmed`
                        WHEN `problem`  THEN `Problem reported`
                        WHEN `question` THEN `Question`
                        WHEN `change`   THEN `Change requested`
                        WHEN `concern`  THEN `Concern raised`
                        WHEN `codecheck` THEN `Code check failed`
                        ELSE |Answer ({ iv_kind })| ).
  ENDMETHOD.


  METHOD user_name.
    DATA ls_address TYPE bapiaddr3.
    DATA lt_return  TYPE STANDARD TABLE OF bapiret2 WITH EMPTY KEY.
    CALL FUNCTION 'BAPI_USER_GET_DETAIL'
      EXPORTING
        username = iv_user
      IMPORTING
        address  = ls_address
      TABLES
        return   = lt_return.
    rv_name = COND #( WHEN ls_address-fullname IS NOT INITIAL THEN ls_address-fullname ELSE iv_user ).
  ENDMETHOD.


  METHOD new_entries.
    LOOP AT it_entries INTO DATA(ls_entry) WHERE at > iv_since.
      APPEND ls_entry TO rt_entries.
    ENDLOOP.
    IF rt_entries IS INITIAL AND it_entries IS NOT INITIAL.
      APPEND it_entries[ lines( it_entries ) ] TO rt_entries.
    ENDIF.
    WHILE lines( rt_entries ) > 5.
      DELETE rt_entries INDEX 1.
    ENDWHILE.
  ENDMETHOD.


  METHOD recipients.
    IF iv_created_by IS NOT INITIAL.
      rt_users = VALUE #( ( iv_created_by ) ).
    ENDIF.
    SELECT DISTINCT event_user FROM zabt_bolt_hist
      WHERE mig_uuid   =  @iv_mig_uuid
        AND actor      =  @zcl_ab_bolt_config=>gc_actor-client
        AND event_user <> @space
      INTO TABLE @DATA(lt_hist).
    LOOP AT lt_hist INTO DATA(ls_hist).
      rt_users = VALUE #( BASE rt_users ( CONV syuname( ls_hist-event_user ) ) ).
    ENDLOOP.
    SORT rt_users.
    DELETE ADJACENT DUPLICATES FROM rt_users.
  ENDMETHOD.


  METHOD mail_addresses.
    DATA ls_address TYPE bapiaddr3.
    DATA lt_return  TYPE STANDARD TABLE OF bapiret2 WITH EMPTY KEY.
    LOOP AT it_users INTO DATA(lv_user).
      CLEAR: ls_address, lt_return.
      CALL FUNCTION 'BAPI_USER_GET_DETAIL'
        EXPORTING
          username = lv_user
        IMPORTING
          address  = ls_address
        TABLES
          return   = lt_return.
      IF ls_address-e_mail IS NOT INITIAL.
        rt_mail = VALUE #( BASE rt_mail ( to_lower( ls_address-e_mail ) ) ).
      ENDIF.
    ENDLOOP.
    SORT rt_mail.
    DELETE ADJACENT DUPLICATES FROM rt_mail.
  ENDMETHOD.


  METHOD subject.
    DATA(lv_heading) = COND string( WHEN is_note-entries IS NOT INITIAL
                                    THEN is_note-entries[ lines( is_note-entries ) ]-heading
                                    ELSE `status updated` ).
    rv_subject = |Bolt: { is_note-form_name } - { lv_heading }|.
    IF strlen( rv_subject ) > 200.
      rv_subject = |{ substring( val = rv_subject len = 197 ) }...|.
    ENDIF.
  ENDMETHOD.


  METHOD body.
    DATA(lv_status) = translate( val = is_note-status from = `_` to = ` ` ).
    rv_html = |<html><body style="font-family:Arial,sans-serif;font-size:13px;color:#14233A">| &&
              |<p>Hello,</p>| &&
              |<p>Vernasoft has posted an update on the migration of <b>{ html( CONV #( is_note-form_name ) ) }</b>| &&
              |{ COND string( WHEN is_note-form_descr IS NOT INITIAL THEN | ({ html( CONV #( is_note-form_descr ) ) })| ) }.</p>| &&
              |<table cellpadding="4" style="border-collapse:collapse;font-size:13px">| &&
              |<tr><td style="color:#4A5A6E">Status</td><td><b>{ html( lv_status ) }</b></td></tr>| &&
              |<tr><td style="color:#4A5A6E">Waiting on</td><td><b>{ html( waiting_text( is_note-waiting_on ) ) }</b></td></tr>| &&
              |{ COND string( WHEN is_note-note IS NOT INITIAL
                              THEN |<tr><td style="color:#4A5A6E">What is needed</td><td>{ html( is_note-note ) }</td></tr>| ) }| &&
              |</table>|.
    LOOP AT is_note-entries INTO DATA(ls_entry).
      rv_html = rv_html &&
                |<hr style="border:0;border-top:1px solid #D3DCE7">| &&
                |<p><b>{ html( ls_entry-heading ) }</b><br><span style="color:#4A5A6E">{ html( ls_entry-at ) }</span></p>| &&
                |<div>{ html( COND string( WHEN strlen( ls_entry-text ) > 4000
                                                        THEN |{ substring( val = ls_entry-text len = 4000 ) } ...|
                                                        ELSE ls_entry-text ) ) }</div>|.
    ENDLOOP.
    rv_html = rv_html &&
              |<hr style="border:0;border-top:1px solid #D3DCE7">| &&
              |<p>Open <b>Bolt</b> in the Fiori launchpad, tab <b>Migrations</b>, and choose { html( CONV #( is_note-form_name ) ) } | &&
              |to see the full history and to answer.</p>| &&
              |<p style="color:#8A97A8;font-size:11px">Automatic message from Bolt, system { sy-sysid } client { sy-mandt }. | &&
              |You receive it because you started this migration or answered on it.</p></body></html>|.
  ENDMETHOD.


  METHOD send.
    TRY.
        DATA(lv_subject) = subject( is_note ).
        DATA(lo_request) = cl_bcs=>create_persistent( ).
        lo_request->set_message_subject( ip_subject = lv_subject ).
        lo_request->set_document( cl_document_bcs=>create_document(
                                    i_type    = 'HTM'
                                    i_text    = cl_document_bcs=>string_to_soli( body( is_note ) )
                                    i_subject = CONV so_obj_des( lv_subject ) ) ).
        LOOP AT it_mail INTO DATA(lv_mail).
          lo_request->add_recipient( cl_cam_address_bcs=>create_internet_address( lv_mail ) ).
        ENDLOOP.
        lo_request->set_send_immediately( abap_true ).
        lo_request->send( ).
      CATCH cx_bcs INTO DATA(lx_bcs).
        rv_error = lx_bcs->get_text( ).
    ENDTRY.
  ENDMETHOD.


  METHOD switched_off.
    SELECT SINGLE low FROM tvarvc
      WHERE name = @gc_switch_off
        AND type = 'P'
      INTO @DATA(lv_low).
    rv_off = xsdbool( sy-subrc = 0 AND lv_low = abap_true ).
  ENDMETHOD.


  METHOD html.
    " Escape, then the two markdown marks the status entries use: **bold** and `code`; line breaks.
    rv_html = escape( val = iv_text format = cl_abap_format=>e_html_text ).
    rv_html = replace( val = rv_html pcre = `\*\*([^*]+)\*\*` with = `<b>$1</b>` occ = 0 ).
    rv_html = replace( val = rv_html pcre = '`([^`]+)`' with = `<code>$1</code>` occ = 0 ).
    rv_html = replace( val = rv_html sub = |\n| with = `<br>` occ = 0 ).
  ENDMETHOD.


  METHOD waiting_text.
    DATA(lv_waiting) = to_lower( iv_waiting_on ).
    rv_text = COND #( WHEN lv_waiting = `operator` OR lv_waiting = `client` THEN `you (action needed in Bolt)`
                      WHEN lv_waiting = `engineer` THEN `Vernasoft`
                      WHEN lv_waiting IS INITIAL THEN `-`
                      ELSE iv_waiting_on ).
  ENDMETHOD.

ENDCLASS.
