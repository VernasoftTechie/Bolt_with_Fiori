"! <p class="shorttext synchronized">Bolt - pre-activation code check</p>
"! v2.4.0 (accuracy plan item 1): checks the ABAP that the engineer put on a
"! migration branch IN THIS SYSTEM, before the client pulls and activates it.
"!   - Every interface src/*.sfpi.xml: its TYPES, parameters, global data,
"!     Initialization and form routines are put into a wrapper report and
"!     syntax-checked (SYNTAX-CHECK FOR itab); the Initialization's input and
"!     output lists are checked against the declarations (BUILD_ISSUES_LOG F87).
"!   - Every driver change docs/driver_change/<PROGRAM>.abap: a program is
"!     checked with its own attributes (TRDIR), an include inside each program
"!     that includes it (D010INC). The active version is checked as well, so a
"!     program that never compiled is reported as such (F102); an include that
"!     no program uses is reported (F103); and with the .diff next to the file,
"!     a change file made on an older version of the program is reported.
"! SYNTAX-CHECK reports the FIRST error of a source only: fix it and run the
"! check again. Nothing is written to SAP or GitHub here (ZCL_AB_BOLT_MIG_SVC
"! posts the result to the status file).
CLASS zcl_ab_bolt_code_check DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    CONSTANTS:
      BEGIN OF gc_severity,
        error   TYPE c LENGTH 1 VALUE 'E',
        warning TYPE c LENGTH 1 VALUE 'W',
        ok      TYPE c LENGTH 1 VALUE 'S',
      END OF gc_severity.

    "! Program name of the interface wrapper (never created - only checked).
    CONSTANTS gc_wrapper TYPE progname VALUE 'ZAB_BOLT_SFPI_CHECK'.

    TYPES:
      BEGIN OF ty_finding,
        object   TYPE string,
        severity TYPE c LENGTH 1,
        text     TYPE string,
        code     TYPE string,
      END OF ty_finding,
      ty_t_finding TYPE STANDARD TABLE OF ty_finding WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_result,
        branch   TYPE string,
        objects  TYPE i,
        errors   TYPE i,
        warnings TYPE i,
        findings TYPE ty_t_finding,
      END OF ty_result.

    "! A parameter, global data object or field symbol of an interface.
    TYPES:
      BEGIN OF ty_decl,
        name       TYPE string,
        typing     TYPE string,
        typename   TYPE string,
        defaultval TYPE string,
        constant   TYPE abap_bool,
        table      TYPE abap_bool,
      END OF ty_decl,
      ty_t_decl TYPE STANDARD TABLE OF ty_decl WITH EMPTY KEY.

    "! The code-relevant parts of an interface (abapGit SFPI XML).
    TYPES:
      BEGIN OF ty_sfpi,
        types        TYPE string_table,
        params       TYPE ty_t_decl,
        globals      TYPE ty_t_decl,
        fieldsymbols TYPE ty_t_decl,
        inputs       TYPE string_table,
        outputs      TYPE string_table,
        init         TYPE string_table,
        forms        TYPE string_table,
      END OF ty_sfpi.

    "! Where a line of the wrapper comes from (section + line in that section).
    TYPES:
      BEGIN OF ty_origin,
        section TYPE string,
        line    TYPE i,
      END OF ty_origin,
      ty_t_origin TYPE STANDARD TABLE OF ty_origin WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_wrapper,
        source TYPE string_table,
        origin TYPE ty_t_origin,
      END OF ty_wrapper.

    TYPES:
      BEGIN OF ty_syntax,
        ok      TYPE abap_bool,
        line    TYPE i,
        word    TYPE string,
        message TYPE string,
      END OF ty_syntax.

    "! A main program with one include statement replaced by the include's new source.
    TYPES:
      BEGIN OF ty_inline,
        source TYPE string_table,
        from   TYPE i,
        count  TYPE i,
        found  TYPE abap_bool,
      END OF ty_inline.

    "! Reads the branch from GitHub and checks every interface and driver change on it.
    METHODS check_branch
      IMPORTING iv_branch        TYPE string
      RETURNING VALUE(rs_result) TYPE ty_result
      RAISING   zcx_ab_bolt.

    "! Heading of the status-file entry: "Code check passed" / "Code check failed".
    CLASS-METHODS heading
      IMPORTING is_result         TYPE ty_result
      RETURNING VALUE(rv_heading) TYPE string.

    "! Text of the status-file entry and of the result on the screen (markdown).
    CLASS-METHODS report
      IMPORTING is_result     TYPE ty_result
      RETURNING VALUE(rv_text) TYPE string.

    CLASS-METHODS check_interface
      IMPORTING iv_object          TYPE string
                iv_xml             TYPE string
      RETURNING VALUE(rt_findings) TYPE ty_t_finding.

    CLASS-METHODS check_driver
      IMPORTING iv_object          TYPE string
                iv_source          TYPE string
                iv_diff            TYPE string OPTIONAL
      RETURNING VALUE(rt_findings) TYPE ty_t_finding.

    CLASS-METHODS parse_sfpi
      IMPORTING iv_xml         TYPE string
      RETURNING VALUE(rs_sfpi) TYPE ty_sfpi.

    CLASS-METHODS wrapper
      IMPORTING is_sfpi           TYPE ty_sfpi
      RETURNING VALUE(rs_wrapper) TYPE ty_wrapper.

    "! Input / output lists of the Initialization against the declarations (F87).
    CLASS-METHODS list_problems
      IMPORTING is_sfpi            TYPE ty_sfpi
      RETURNING VALUE(rt_findings) TYPE ty_t_finding.

    CLASS-METHODS syntax
      IMPORTING it_source        TYPE string_table
                is_dir           TYPE trdir
      RETURNING VALUE(rs_syntax) TYPE ty_syntax.

    "! The source the change file was made on: the new source with the hunks of
    "! the unified diff applied backwards.
    CLASS-METHODS base_of_diff
      IMPORTING it_new         TYPE string_table
                iv_diff        TYPE string
      RETURNING VALUE(rt_base) TYPE string_table.

    CLASS-METHODS inline_include
      IMPORTING it_master        TYPE string_table
                it_include       TYPE string_table
                iv_include       TYPE csequence
      RETURNING VALUE(rs_inline) TYPE ty_inline.

    "! First line that differs (trailing blanks and trailing empty lines ignored); 0 = equal.
    CLASS-METHODS first_difference
      IMPORTING it_a         TYPE string_table
                it_b         TYPE string_table
      RETURNING VALUE(rv_line) TYPE i.

    CLASS-METHODS to_lines
      IMPORTING iv_text         TYPE string
      RETURNING VALUE(rt_lines) TYPE string_table.

  PROTECTED SECTION.
  PRIVATE SECTION.
    CLASS-METHODS section
      IMPORTING iv_xml        TYPE string
                iv_tag        TYPE string
      RETURNING VALUE(rv_xml) TYPE string.

    "! Every <tag>value</tag> and <tag/> (= empty value), in order.
    CLASS-METHODS values
      IMPORTING iv_xml           TYPE string
                iv_tag           TYPE string
                iv_unescape      TYPE abap_bool DEFAULT abap_true
      RETURNING VALUE(rt_values) TYPE string_table.

    CLASS-METHODS field
      IMPORTING iv_xml          TYPE string
                iv_tag          TYPE string
      RETURNING VALUE(rv_value) TYPE string.

    CLASS-METHODS decls
      IMPORTING iv_xml          TYPE string
                iv_tag          TYPE string
                iv_table        TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rt_decls) TYPE ty_t_decl.

    CLASS-METHODS unescape
      IMPORTING iv_text        TYPE string
      RETURNING VALUE(rv_text) TYPE string.

    CLASS-METHODS declaration
      IMPORTING is_decl        TYPE ty_decl
                iv_param       TYPE abap_bool
                it_local_tabs  TYPE string_table
      RETURNING VALUE(rv_line) TYPE string.

    CLASS-METHODS is_table_type
      IMPORTING iv_typename     TYPE string
      RETURNING VALUE(rv_table) TYPE abap_bool.

    CLASS-METHODS add_line
      IMPORTING iv_line    TYPE string
                iv_section TYPE string
                iv_index   TYPE i
      CHANGING  cs_wrapper TYPE ty_wrapper.

    "! One finding from the check of the new source and of the active version.
    CLASS-METHODS judge
      IMPORTING iv_object         TYPE string
                iv_context        TYPE string
                is_new            TYPE ty_syntax
                is_active         TYPE ty_syntax
                it_source         TYPE string_table
                iv_from           TYPE i DEFAULT 1
                iv_count          TYPE i DEFAULT 0
      RETURNING VALUE(rs_finding) TYPE ty_finding.

    CLASS-METHODS line_at
      IMPORTING it_lines       TYPE string_table
                iv_line        TYPE i
      RETURNING VALUE(rv_text) TYPE string.

    CLASS-METHODS rtrim
      IMPORTING iv_text        TYPE string
      RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.



CLASS zcl_ab_bolt_code_check IMPLEMENTATION.

  METHOD check_branch.
    DATA lv_diff TYPE string.

    DATA(lo_github) = zcl_ab_bolt_github=>from_setup( ).
    rs_result-branch = iv_branch.

    " 1. Interfaces (abapGit: src/<name>.sfpi.xml).
    DATA(lt_src) = lo_github->list_folder( iv_branch = iv_branch iv_path = `src` ).
    LOOP AT lt_src INTO DATA(ls_item) WHERE type = `file` AND name CP '*.sfpi.xml'.
      DATA(lv_object) = to_upper( substring_before( val = ls_item-name sub = `.sfpi.xml` case = abap_false ) ).
      DATA(ls_xml) = lo_github->get_file( iv_branch = iv_branch iv_path = ls_item-path ).
      DATA(lt_found) = check_interface( iv_object = |{ lv_object } (interface)| iv_xml = ls_xml-text ).
      APPEND LINES OF lt_found TO rs_result-findings.
      rs_result-objects += 1.
    ENDLOOP.

    " 2. Driver changes (docs/driver_change/<PROGRAM>.abap + <PROGRAM>.diff).
    DATA(lt_driver) = lo_github->list_folder( iv_branch = iv_branch iv_path = `docs/driver_change` ).
    LOOP AT lt_driver INTO ls_item WHERE type = `file` AND name CP '*.abap'.
      DATA(lv_prog) = to_upper( substring_before( val = ls_item-name sub = `.abap` case = abap_false ) ).
      DATA(ls_source) = lo_github->get_file( iv_branch = iv_branch iv_path = ls_item-path ).
      CLEAR lv_diff.
      DATA(lv_diff_name) = |{ lv_prog }.diff|.
      LOOP AT lt_driver INTO DATA(ls_diff) WHERE type = `file` AND name CP lv_diff_name.
        DATA(ls_diff_file) = lo_github->get_file( iv_branch = iv_branch iv_path = ls_diff-path ).
        lv_diff = ls_diff_file-text.
      ENDLOOP.
      lt_found = check_driver( iv_object = lv_prog iv_source = ls_source-text iv_diff = lv_diff ).
      APPEND LINES OF lt_found TO rs_result-findings.
      rs_result-objects += 1.
    ENDLOOP.

    LOOP AT rs_result-findings INTO DATA(ls_finding).
      CASE ls_finding-severity.
        WHEN gc_severity-error.
          rs_result-errors += 1.
        WHEN gc_severity-warning.
          rs_result-warnings += 1.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.


  METHOD heading.
    rv_heading = COND #( WHEN is_result-errors > 0 THEN `Code check failed` ELSE `Code check passed` ).
  ENDMETHOD.


  METHOD report.
    DATA(lv_nl) = cl_abap_char_utilities=>newline.
    rv_text = |Pre-activation code check in SAP system { sy-sysid } client { sy-mandt } (user { sy-uname }): | &&
              |{ is_result-objects } object(s), { is_result-errors } error(s), { is_result-warnings } warning(s).|.
    IF is_result-objects = 0.
      rv_text = |{ rv_text }{ lv_nl }{ lv_nl }Nothing to check yet: no interface in src/ and no driver change in docs/driver_change/ on this branch.|.
      RETURN.
    ENDIF.
    rv_text = |{ rv_text }{ lv_nl }|.
    LOOP AT is_result-findings INTO DATA(ls_finding).
      DATA(lv_tag) = SWITCH string( ls_finding-severity
                                    WHEN gc_severity-error   THEN `ERROR`
                                    WHEN gc_severity-warning THEN `WARNING`
                                    ELSE `OK` ).
      rv_text = |{ rv_text }{ lv_nl }- **{ lv_tag }** { ls_finding-object }: { ls_finding-text }|.
      IF ls_finding-code IS NOT INITIAL.
        DATA(lv_code) = condense( ls_finding-code ).
        REPLACE ALL OCCURRENCES OF '`' IN lv_code WITH `'`.
        IF strlen( lv_code ) > 160.
          lv_code = |{ substring( val = lv_code len = 160 ) }...|.
        ENDIF.
        rv_text = |{ rv_text } - code: `{ lv_code }`|.
      ENDIF.
    ENDLOOP.
    IF is_result-errors > 0.
      rv_text = |{ rv_text }{ lv_nl }{ lv_nl }The syntax check stops at the first error of each object: after the fix, run the check again.|.
    ENDIF.
  ENDMETHOD.


  METHOD check_interface.
    DATA(ls_sfpi) = parse_sfpi( iv_xml ).

    LOOP AT list_problems( ls_sfpi ) INTO DATA(ls_problem).
      ls_problem-object = iv_object.
      APPEND ls_problem TO rt_findings.
    ENDLOOP.

    DATA(ls_wrapper) = wrapper( ls_sfpi ).
    DATA(ls_syntax) = syntax( it_source = ls_wrapper-source
                              is_dir    = VALUE #( name = gc_wrapper subc = '1' fixpt = abap_true uccheck = abap_true ) ).
    IF ls_syntax-ok = abap_true.
      APPEND VALUE #( object   = iv_object
                      severity = gc_severity-ok
                      text     = |No syntax error in the types, parameters, global data and Initialization ({ lines( ls_sfpi-init ) } code lines).| )
        TO rt_findings.
      RETURN.
    ENDIF.

    DATA ls_origin TYPE ty_origin.
    IF ls_syntax-line > 0.
      ls_origin = VALUE #( ls_wrapper-origin[ ls_syntax-line ] OPTIONAL ).
    ENDIF.
    DATA(lv_where) = COND string( WHEN ls_origin-line > 0 THEN |{ ls_origin-section } line { ls_origin-line }|
                                  WHEN ls_origin-section IS NOT INITIAL THEN ls_origin-section
                                  ELSE |line { ls_syntax-line } of the check program| ).
    APPEND VALUE #( object   = iv_object
                    severity = gc_severity-error
                    text     = |{ lv_where }: { ls_syntax-message }|
                    code     = line_at( it_lines = ls_wrapper-source iv_line = ls_syntax-line ) ) TO rt_findings.
  ENDMETHOD.


  METHOD check_driver.
    DATA lt_active TYPE string_table.
    DATA lt_master TYPE string_table.
    DATA ls_master_dir TYPE trdir.

    DATA(lv_name) = to_upper( condense( iv_object ) ).
    DATA(lt_new) = to_lines( iv_source ).

    SELECT SINGLE * FROM trdir WHERE name = @lv_name INTO @DATA(ls_dir).
    IF sy-subrc <> 0.
      APPEND VALUE #( object   = lv_name
                      severity = gc_severity-error
                      text     = |{ lv_name } does not exist on system { sy-sysid } - the change file cannot be used here.| ) TO rt_findings.
      RETURN.
    ENDIF.
    READ REPORT lv_name INTO lt_active.

    " 1. Was the change file made on the version that is active now?
    IF iv_diff IS NOT INITIAL AND lt_active IS NOT INITIAL.
      DATA(lt_base) = base_of_diff( it_new = lt_new iv_diff = iv_diff ).
      DATA(lv_first) = first_difference( it_a = lt_active it_b = lt_base ).
      IF lv_first > 0.
        APPEND VALUE #( object   = lv_name
                        severity = gc_severity-warning
                        text     = |The active { lv_name } differs from the version the change file was made on (first difference at line { lv_first }). | &&
                                   |Taking the file over would undo that change: the engineer has to redo the change on the current version.|
                        code     = line_at( it_lines = lt_active iv_line = lv_first ) ) TO rt_findings.
      ENDIF.
    ENDIF.

    " 2. Syntax - a program with its own attributes, an include inside each program that includes it.
    IF ls_dir-subc <> 'I'.
      APPEND judge( iv_object  = lv_name
                    iv_context = ``
                    is_new     = syntax( it_source = lt_new is_dir = ls_dir )
                    is_active  = syntax( it_source = lt_active is_dir = ls_dir )
                    it_source  = lt_new ) TO rt_findings.
      RETURN.
    ENDIF.

    SELECT master FROM d010inc WHERE include = @lv_name ORDER BY master INTO TABLE @DATA(lt_masters) UP TO 5 ROWS.
    IF lt_masters IS INITIAL.
      APPEND VALUE #( object   = lv_name
                      severity = gc_severity-warning
                      text     = |{ lv_name } is an include that no program includes - it never runs, so it needs no change (F103).| ) TO rt_findings.
      RETURN.
    ENDIF.
    LOOP AT lt_masters INTO DATA(ls_master).
      CLEAR lt_master.
      READ REPORT ls_master-master INTO lt_master.
      CLEAR ls_master_dir.
      SELECT SINGLE * FROM trdir WHERE name = @ls_master-master INTO @ls_master_dir.
      DATA(ls_inline) = inline_include( it_master = lt_master it_include = lt_new iv_include = lv_name ).
      IF ls_inline-found = abap_false.
        APPEND VALUE #( object   = lv_name
                        severity = gc_severity-warning
                        text     = |Included in { ls_master-master } through another include - not checked in that program.| ) TO rt_findings.
        CONTINUE.
      ENDIF.
      APPEND judge( iv_object  = lv_name
                    iv_context = | in program { ls_master-master }|
                    is_new     = syntax( it_source = ls_inline-source is_dir = ls_master_dir )
                    is_active  = syntax( it_source = lt_master is_dir = ls_master_dir )
                    it_source  = ls_inline-source
                    iv_from    = ls_inline-from
                    iv_count   = ls_inline-count ) TO rt_findings.
    ENDLOOP.
  ENDMETHOD.


  METHOD judge.
    rs_finding-object = iv_object.
    IF is_new-ok = abap_true.
      rs_finding-severity = gc_severity-ok.
      rs_finding-text     = |No syntax error{ iv_context }.|.
      RETURN.
    ENDIF.

    DATA(lv_where) = |line { is_new-line }{ iv_context }|.
    IF iv_count > 0.
      IF is_new-line >= iv_from AND is_new-line < iv_from + iv_count.
        lv_where = |line { is_new-line - iv_from + 1 }{ iv_context }|.
        rs_finding-code = line_at( it_lines = it_source iv_line = is_new-line ).
      ELSE.
        lv_where = |outside the changed include{ iv_context } (line { is_new-line } of the program or of one of its other includes)|.
      ENDIF.
    ELSE.
      rs_finding-code = line_at( it_lines = it_source iv_line = is_new-line ).
    ENDIF.

    rs_finding-severity = gc_severity-error.
    IF is_active-ok = abap_false AND is_active-message = is_new-message.
      rs_finding-text = |Does not compile in this system even without our change ({ lv_where }: { is_new-message }). | &&
                        |It is not a working program - do not change it (F102).|.
    ELSEIF is_active-ok = abap_false.
      rs_finding-text = |{ lv_where }: { is_new-message } (the active version has a syntax error as well: line { is_active-line }: { is_active-message })|.
    ELSE.
      rs_finding-text = |{ lv_where }: { is_new-message }|.
    ENDIF.
  ENDMETHOD.


  METHOD parse_sfpi.
    rs_sfpi-types   = values( iv_xml = section( iv_xml = iv_xml iv_tag = `TYPES` ) iv_tag = `FPCLINE` ).
    rs_sfpi-init    = values( iv_xml = section( iv_xml = iv_xml iv_tag = `INITIALIZATION` ) iv_tag = `FPCLINE` ).
    rs_sfpi-forms   = values( iv_xml = section( iv_xml = iv_xml iv_tag = `FORMS` ) iv_tag = `FPCLINE` ).
    rs_sfpi-inputs  = values( iv_xml = section( iv_xml = iv_xml iv_tag = `INPUT_PARAMETERS` ) iv_tag = `FPPARAMETER` ).
    rs_sfpi-outputs = values( iv_xml = section( iv_xml = iv_xml iv_tag = `OUTPUT_PARAMETERS` ) iv_tag = `FPPARAMETER` ).
    rs_sfpi-globals = decls( iv_xml = section( iv_xml = iv_xml iv_tag = `GLOBAL_DATA` ) iv_tag = `SFPGDATA` ).

    DO 4 TIMES.
      DATA(lv_section) = SWITCH string( sy-index WHEN 1 THEN `IMPORT_PARAMETERS` WHEN 2 THEN `EXPORT_PARAMETERS`
                                                 WHEN 3 THEN `CHANGING_PARAMETERS` ELSE `TABLE_PARAMETERS` ).
      DATA(lt_decls) = decls( iv_xml   = section( iv_xml = iv_xml iv_tag = lv_section )
                              iv_tag   = `SFPIOPAR`
                              iv_table = xsdbool( lv_section = `TABLE_PARAMETERS` ) ).
      APPEND LINES OF lt_decls TO rs_sfpi-params.
    ENDDO.
    " The standard parameters (/1BCDWB/DOCPARAMS ...) are never used by the code.
    DELETE rs_sfpi-params WHERE name CP '/*'.

    " Field symbols: one NAME / TYPING / TYPENAME per entry.
    DATA(lv_fs) = section( iv_xml = iv_xml iv_tag = `FIELDSYMBOLS` ).
    DATA(lt_fs_names)  = values( iv_xml = lv_fs iv_tag = `NAME` ).
    DATA(lt_fs_typing) = values( iv_xml = lv_fs iv_tag = `TYPING` ).
    DATA(lt_fs_types)  = values( iv_xml = lv_fs iv_tag = `TYPENAME` ).
    LOOP AT lt_fs_names INTO DATA(lv_fs_name).
      DATA(lv_index) = sy-tabix.
      APPEND VALUE #( name     = lv_fs_name
                      typing   = to_upper( VALUE string( lt_fs_typing[ lv_index ] OPTIONAL ) )
                      typename = VALUE #( lt_fs_types[ lv_index ] OPTIONAL ) ) TO rs_sfpi-fieldsymbols.
    ENDLOOP.
  ENDMETHOD.


  METHOD wrapper.
    DATA lt_local_tabs TYPE string_table.
    DATA lv_type_name  TYPE string.

    " Table types declared in the interface's own TYPES section.
    LOOP AT is_sfpi-types INTO DATA(lv_types_line).
      FIND FIRST OCCURRENCE OF REGEX '([A-Za-z0-9_]+)\s+TYPE\s+(STANDARD\s+|SORTED\s+|HASHED\s+|ANY\s+|INDEX\s+)?TABLE\s'
        IN lv_types_line IGNORING CASE SUBMATCHES lv_type_name.
      IF sy-subrc = 0.
        APPEND to_upper( lv_type_name ) TO lt_local_tabs.
      ENDIF.
    ENDLOOP.

    add_line( EXPORTING iv_line = |REPORT { to_lower( gc_wrapper ) }.| iv_section = `` iv_index = 0
              CHANGING  cs_wrapper = rs_wrapper ).
    LOOP AT is_sfpi-types INTO lv_types_line.
      add_line( EXPORTING iv_line = lv_types_line iv_section = `TYPES` iv_index = sy-tabix
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.
    LOOP AT is_sfpi-params INTO DATA(ls_param).
      add_line( EXPORTING iv_line    = declaration( is_decl = ls_param iv_param = abap_true it_local_tabs = lt_local_tabs )
                          iv_section = |Parameter { ls_param-name }|
                          iv_index   = 0
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.
    LOOP AT is_sfpi-globals INTO DATA(ls_global).
      add_line( EXPORTING iv_line    = declaration( is_decl = ls_global iv_param = abap_false it_local_tabs = lt_local_tabs )
                          iv_section = |Global data { ls_global-name }|
                          iv_index   = 0
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.
    LOOP AT is_sfpi-fieldsymbols INTO DATA(ls_fs).
      add_line( EXPORTING iv_line    = COND #( WHEN ls_fs-typename IS INITIAL
                                               THEN |FIELD-SYMBOLS { ls_fs-name } TYPE any.|
                                               ELSE |FIELD-SYMBOLS { ls_fs-name } { COND string( WHEN ls_fs-typing IS INITIAL THEN `TYPE` ELSE ls_fs-typing ) } { ls_fs-typename }.| )
                          iv_section = |Field symbol { ls_fs-name }|
                          iv_index   = 0
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.

    add_line( EXPORTING iv_line = `START-OF-SELECTION.` iv_section = `` iv_index = 0 CHANGING cs_wrapper = rs_wrapper ).
    add_line( EXPORTING iv_line = `  PERFORM bolt_initialization.` iv_section = `` iv_index = 0 CHANGING cs_wrapper = rs_wrapper ).
    add_line( EXPORTING iv_line = `FORM bolt_initialization.` iv_section = `` iv_index = 0 CHANGING cs_wrapper = rs_wrapper ).
    LOOP AT is_sfpi-init INTO DATA(lv_init_line).
      add_line( EXPORTING iv_line = lv_init_line iv_section = `Initialization` iv_index = sy-tabix
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.
    add_line( EXPORTING iv_line = `ENDFORM.` iv_section = `Initialization (end)` iv_index = 0 CHANGING cs_wrapper = rs_wrapper ).
    LOOP AT is_sfpi-forms INTO DATA(lv_form_line).
      add_line( EXPORTING iv_line = lv_form_line iv_section = `Form routines` iv_index = sy-tabix
                CHANGING  cs_wrapper = rs_wrapper ).
    ENDLOOP.
  ENDMETHOD.


  METHOD add_line.
    APPEND iv_line TO cs_wrapper-source.
    APPEND VALUE #( section = iv_section line = iv_index ) TO cs_wrapper-origin.
  ENDMETHOD.


  METHOD declaration.
    DATA(lv_name)   = to_lower( is_decl-name ).
    DATA(lv_type)   = condense( is_decl-typename ).
    DATA(lv_typing) = COND string( WHEN is_decl-typing IS INITIAL THEN `TYPE` ELSE to_upper( condense( is_decl-typing ) ) ).
    DATA(lv_type_upper) = to_upper( lv_type ).
    DATA(lv_default)    = COND string( WHEN is_decl-defaultval IS INITIAL THEN `IS INITIAL` ELSE is_decl-defaultval ).

    IF lv_type IS INITIAL.
      rv_line = |DATA { lv_name } TYPE string. " no type in the interface|.
      RETURN.
    ENDIF.
    " A table parameter typed with a structure is a table of that structure.
    IF is_decl-table = abap_true AND ( lv_typing = `TYPE` OR lv_typing = `LIKE` )
       AND NOT line_exists( it_local_tabs[ table_line = lv_type_upper ] )
       AND is_table_type( lv_type ) = abap_false.
      rv_line = |DATA { lv_name } { lv_typing } STANDARD TABLE OF { lv_type } WITH DEFAULT KEY.|.
      RETURN.
    ENDIF.
    IF is_decl-constant = abap_true.
      rv_line = |CONSTANTS { lv_name } { lv_typing } { lv_type } VALUE { lv_default }.|.
    ELSEIF is_decl-defaultval IS NOT INITIAL AND iv_param = abap_false.
      rv_line = |DATA { lv_name } { lv_typing } { lv_type } VALUE { is_decl-defaultval }.|.
    ELSE.
      rv_line = |DATA { lv_name } { lv_typing } { lv_type }.|.
    ENDIF.
  ENDMETHOD.


  METHOD is_table_type.
    DATA lo_type TYPE REF TO cl_abap_typedescr.

    rv_table = abap_false.
    cl_abap_typedescr=>describe_by_name( EXPORTING  p_name         = iv_typename
                                         RECEIVING  p_descr_ref    = lo_type
                                         EXCEPTIONS type_not_found = 1
                                                    OTHERS         = 2 ).
    IF sy-subrc = 0 AND lo_type IS BOUND.
      rv_table = xsdbool( lo_type->kind = cl_abap_typedescr=>kind_table ).
    ENDIF.
  ENDMETHOD.


  METHOD list_problems.
    DATA lt_known TYPE string_table.

    LOOP AT is_sfpi-params INTO DATA(ls_param).
      APPEND to_upper( ls_param-name ) TO lt_known.
    ENDLOOP.
    LOOP AT is_sfpi-globals INTO DATA(ls_global).
      APPEND to_upper( ls_global-name ) TO lt_known.
    ENDLOOP.
    SORT lt_known.

    DO 2 TIMES.
      DATA(lv_kind) = COND string( WHEN sy-index = 1 THEN `input` ELSE `output` ).
      DATA(lt_list) = COND string_table( WHEN sy-index = 1 THEN is_sfpi-inputs ELSE is_sfpi-outputs ).
      LOOP AT lt_list INTO DATA(lv_listed).
        DATA(lv_name) = to_upper( condense( lv_listed ) ).
        IF lv_name IS INITIAL.
          CONTINUE.
        ENDIF.
        IF lv_name CP 'SY-*'.
          APPEND VALUE #( severity = gc_severity-warning
                          text     = |{ lv_name } is listed as an { lv_kind } parameter of the Initialization: system fields are always | &&
                                     |available there and are never listed (F87) - remove it.| ) TO rt_findings.
        ELSEIF lv_name CS '-'.
          APPEND VALUE #( severity = gc_severity-warning
                          text     = |{ lv_name } is listed as an { lv_kind } parameter of the Initialization: list | &&
                                     |{ substring_before( val = lv_name sub = `-` ) } instead of its component (F87).| ) TO rt_findings.
        ELSEIF NOT line_exists( lt_known[ table_line = lv_name ] ).
          APPEND VALUE #( severity = gc_severity-error
                          text     = |{ lv_name } is listed as an { lv_kind } parameter of the Initialization but is neither an | &&
                                     |interface parameter nor global data.| ) TO rt_findings.
        ENDIF.
      ENDLOOP.
    ENDDO.
  ENDMETHOD.


  METHOD syntax.
    DATA lv_message TYPE string.
    DATA lv_line    TYPE i.
    DATA lv_word    TYPE string.

    SYNTAX-CHECK FOR it_source MESSAGE lv_message LINE lv_line WORD lv_word DIRECTORY ENTRY is_dir.
    rs_syntax = VALUE #( ok      = xsdbool( sy-subrc = 0 )
                         line    = lv_line
                         word    = lv_word
                         message = lv_message ).
    IF rs_syntax-ok = abap_false AND rs_syntax-message IS INITIAL.
      rs_syntax-message = |The syntax check could not run (return code { sy-subrc }).|.
    ENDIF.
  ENDMETHOD.


  METHOD base_of_diff.
    DATA lv_new_start TYPE string.
    DATA lv_old_part  TYPE string.
    DATA lv_old_count TYPE string.
    DATA lv_pos       TYPE i VALUE 1.
    DATA lv_in_hunk   TYPE abap_bool.

    DATA(lv_count) = lines( it_new ).
    " The newline at the end of the file is not an (empty) context line.
    DATA(lt_diff) = to_lines( iv_diff ).
    DO.
      DATA(lv_last) = lines( lt_diff ).
      IF lv_last = 0.
        EXIT.
      ENDIF.
      DATA(lv_last_line) = lt_diff[ lv_last ].
      IF lv_last_line IS NOT INITIAL.
        EXIT.
      ENDIF.
      DELETE lt_diff INDEX lv_last.
    ENDDO.
    LOOP AT lt_diff INTO DATA(lv_diff_line).
      IF strlen( lv_diff_line ) >= 2 AND substring( val = lv_diff_line len = 2 ) = `@@`.
        FIND FIRST OCCURRENCE OF REGEX '^@@ -([0-9]+(,[0-9]+)?) \+([0-9]+)' IN lv_diff_line
          SUBMATCHES lv_old_part lv_old_count lv_new_start.
        IF sy-subrc <> 0.
          CONTINUE.
        ENDIF.
        " Unchanged lines before the hunk.
        DATA(lv_start) = CONV i( lv_new_start ).
        WHILE lv_pos < lv_start AND lv_pos <= lv_count.
          APPEND it_new[ lv_pos ] TO rt_base.
          lv_pos += 1.
        ENDWHILE.
        lv_in_hunk = abap_true.
        CONTINUE.
      ENDIF.
      IF lv_in_hunk = abap_false.
        CONTINUE.          " file header (--- / +++)
      ENDIF.
      DATA(lv_mark) = COND string( WHEN lv_diff_line IS INITIAL THEN ` ` ELSE substring( val = lv_diff_line len = 1 ) ).
      DATA(lv_text) = COND string( WHEN strlen( lv_diff_line ) > 1 THEN substring( val = lv_diff_line off = 1 ) ).
      CASE lv_mark.
        WHEN ` `.
          APPEND lv_text TO rt_base.
          lv_pos += 1.
        WHEN `-`.
          APPEND lv_text TO rt_base.
        WHEN `+`.
          lv_pos += 1.
      ENDCASE.
    ENDLOOP.
    WHILE lv_pos <= lv_count.
      APPEND it_new[ lv_pos ] TO rt_base.
      lv_pos += 1.
    ENDWHILE.
  ENDMETHOD.


  METHOD inline_include.
    DATA lv_rest TYPE string.
    DATA lv_code TYPE string.

    DATA(lv_include) = to_upper( condense( CONV string( iv_include ) ) ).
    DATA(lv_stmt_1) = |INCLUDE { lv_include }.|.
    DATA(lv_stmt_2) = |INCLUDE { lv_include } .|.
    DATA(lv_stmt_3) = |INCLUDE { lv_include } IF FOUND.|.

    LOOP AT it_master INTO DATA(lv_line).
      IF rs_inline-found = abap_false AND lv_line IS NOT INITIAL AND substring( val = lv_line len = 1 ) <> `*`.
        SPLIT lv_line AT '"' INTO lv_code lv_rest.
        lv_code = to_upper( condense( lv_code ) ).
        IF lv_code = lv_stmt_1 OR lv_code = lv_stmt_2 OR lv_code = lv_stmt_3.
          rs_inline-found = abap_true.
          rs_inline-from  = lines( rs_inline-source ) + 1.
          rs_inline-count = lines( it_include ).
          APPEND LINES OF it_include TO rs_inline-source.
          CONTINUE.
        ENDIF.
      ENDIF.
      APPEND lv_line TO rs_inline-source.
    ENDLOOP.
  ENDMETHOD.


  METHOD first_difference.
    DATA(lv_count_a) = lines( it_a ).
    DATA(lv_count_b) = lines( it_b ).
    " Trailing empty lines do not count.
    WHILE lv_count_a > 0.
      DATA(lv_last_a) = rtrim( it_a[ lv_count_a ] ).
      IF lv_last_a IS NOT INITIAL.
        EXIT.
      ENDIF.
      lv_count_a -= 1.
    ENDWHILE.
    WHILE lv_count_b > 0.
      DATA(lv_last_b) = rtrim( it_b[ lv_count_b ] ).
      IF lv_last_b IS NOT INITIAL.
        EXIT.
      ENDIF.
      lv_count_b -= 1.
    ENDWHILE.

    rv_line = 0.
    DATA(lv_max) = nmax( val1 = lv_count_a val2 = lv_count_b ).
    DO lv_max TIMES.
      DATA(lv_index) = sy-index.
      IF lv_index > lv_count_a OR lv_index > lv_count_b.
        rv_line = lv_index.
        RETURN.
      ENDIF.
      IF rtrim( it_a[ lv_index ] ) <> rtrim( it_b[ lv_index ] ).
        rv_line = lv_index.
        RETURN.
      ENDIF.
    ENDDO.
  ENDMETHOD.


  METHOD to_lines.
    DATA(lv_text) = iv_text.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN lv_text WITH cl_abap_char_utilities=>newline.
    SPLIT lv_text AT cl_abap_char_utilities=>newline INTO TABLE rt_lines.
  ENDMETHOD.


  METHOD section.
    DATA(lv_open)  = |<{ iv_tag }>|.
    DATA(lv_close) = |</{ iv_tag }>|.
    DATA(lv_from) = find( val = iv_xml sub = lv_open ).
    IF lv_from < 0.
      RETURN.
    ENDIF.
    lv_from = lv_from + strlen( lv_open ).
    DATA(lv_to) = find( val = iv_xml sub = lv_close off = lv_from ).
    IF lv_to < 0.
      RETURN.
    ENDIF.
    rv_xml = substring( val = iv_xml off = lv_from len = lv_to - lv_from ).
  ENDMETHOD.


  METHOD values.
    DATA lv_offset TYPE i.

    DATA(lv_open)   = |<{ iv_tag }>|.
    DATA(lv_close)  = |</{ iv_tag }>|.
    DATA(lv_empty)  = |<{ iv_tag }/>|.
    DATA(lv_length) = strlen( iv_xml ).
    WHILE lv_offset < lv_length.
      DATA(lv_at_open)  = find( val = iv_xml sub = lv_open off = lv_offset ).
      DATA(lv_at_empty) = find( val = iv_xml sub = lv_empty off = lv_offset ).
      IF lv_at_open < 0 AND lv_at_empty < 0.
        EXIT.
      ENDIF.
      IF lv_at_empty >= 0 AND ( lv_at_open < 0 OR lv_at_empty < lv_at_open ).
        APPEND `` TO rt_values.
        lv_offset = lv_at_empty + strlen( lv_empty ).
        CONTINUE.
      ENDIF.
      DATA(lv_start) = lv_at_open + strlen( lv_open ).
      DATA(lv_end) = find( val = iv_xml sub = lv_close off = lv_start ).
      IF lv_end < 0.
        EXIT.
      ENDIF.
      DATA(lv_value) = substring( val = iv_xml off = lv_start len = lv_end - lv_start ).
      IF iv_unescape = abap_true.
        lv_value = unescape( lv_value ).
      ENDIF.
      APPEND lv_value TO rt_values.
      lv_offset = lv_end + strlen( lv_close ).
    ENDWHILE.
  ENDMETHOD.


  METHOD field.
    DATA(lt_values) = values( iv_xml = iv_xml iv_tag = iv_tag ).
    rv_value = VALUE #( lt_values[ 1 ] OPTIONAL ).
  ENDMETHOD.


  METHOD decls.
    LOOP AT values( iv_xml = iv_xml iv_tag = iv_tag iv_unescape = abap_false ) INTO DATA(lv_record).
      DATA(lv_name) = condense( field( iv_xml = lv_record iv_tag = `NAME` ) ).
      IF lv_name IS INITIAL.
        CONTINUE.
      ENDIF.
      APPEND VALUE #( name       = to_upper( lv_name )
                      typing     = to_upper( condense( field( iv_xml = lv_record iv_tag = `TYPING` ) ) )
                      typename   = condense( field( iv_xml = lv_record iv_tag = `TYPENAME` ) )
                      defaultval = field( iv_xml = lv_record iv_tag = `DEFAULTVAL` )
                      constant   = xsdbool( condense( field( iv_xml = lv_record iv_tag = `CONSTANT` ) ) = `X` )
                      table      = iv_table ) TO rt_decls.
    ENDLOOP.
  ENDMETHOD.


  METHOD unescape.
    rv_text = iv_text.
    REPLACE ALL OCCURRENCES OF `&lt;` IN rv_text WITH `<`.
    REPLACE ALL OCCURRENCES OF `&gt;` IN rv_text WITH `>`.
    REPLACE ALL OCCURRENCES OF `&quot;` IN rv_text WITH `"`.
    REPLACE ALL OCCURRENCES OF `&apos;` IN rv_text WITH `'`.
    REPLACE ALL OCCURRENCES OF `&#9;` IN rv_text WITH cl_abap_char_utilities=>horizontal_tab.
    REPLACE ALL OCCURRENCES OF `&amp;` IN rv_text WITH `&`.
  ENDMETHOD.


  METHOD line_at.
    CLEAR rv_text.
    IF iv_line > 0.
      rv_text = VALUE #( it_lines[ iv_line ] OPTIONAL ).
    ENDIF.
  ENDMETHOD.


  METHOD rtrim.
    rv_text = iv_text.
    REPLACE FIRST OCCURRENCE OF REGEX '\s+$' IN rv_text WITH ``.
  ENDMETHOD.

ENDCLASS.
