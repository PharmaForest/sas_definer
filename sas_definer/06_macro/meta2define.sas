/*** HELP START ***//*

### Macro `%meta2define()` (formerly `%definexml()`)

Creates a Define-XML file from information datasets (header, datasets, variables,
valuelevel, codes, methods, comments, documents).
Use `%definexml_attributes_for()` to create the input datasets with the expected structure.

Original work: Copyright (c) 2016 Katja Glass (MIT License).

#### Parameters

- `outfile` : output file name (required)
- `indat_header` : general information dataset (default `header`, required)
- `indat_datasets` : datasets information (default `datasets`, required)
- `indat_variables` : variables information (default `variables`, required)
- `indat_valuelevel` : value level information (default `valuelevel`)
- `indat_codes` : code list information (default `codes`)
- `indat_methods` : method information (default `methods`)
- `indat_comment` : comment information (default `comments`)
- `indat_documents` : document information (default `documents`)
- `indat_wherecl` : where clause definitions referenced by the analysis results (default `where_clauses`)
- `indat_arm` : Analysis Results Metadata (ARM) information (default `analysis_results`)

If `indat_arm` does not exist or has no usable record, no ARM is written.

ARM input (one record per analysis dataset; columns `DISPLAYID DISPLAYNAME RESULTNAME REASON PURPOSE
PARAMCD ANALYSISVARIABLES ANALYSISDATASET WHERECLAUSEOID DOCUMENTATION REFLEAFID CONTEXT
PROGRAMMINGCODE PROGRAMLEAFID`):

- A record with `DISPLAYID` starts a new `arm:ResultDisplay` (and its first `arm:AnalysisResult`).
- A record with blank `DISPLAYID` and blank `RESULTNAME` continues the previous analysis result
  and adds another `arm:AnalysisDataset` to it. Only `ANALYSISDATASET`, `ANALYSISVARIABLES`
  and `WHERECLAUSEOID` are read from such a record; the other columns may be left blank.
- A record with blank `DISPLAYID` and a `RESULTNAME` starts another analysis result in the same display.
- `ANALYSISVARIABLES` is a comma-separated list of variable names.
- `PARAMCD` (if filled) sets `ParameterOID` to `IT.<first dataset>.PARAMCD`.
- `DISPLAYID`, `REFLEAFID`, `PROGRAMLEAFID` are linked to `def:DocumentRef` when they match a leaf ID in `documents`.
- Where clauses (`indat_wherecl`: `WHERECLAUSEOID SEQ SOFTHARD ITEMOID COMPARATOR VALUES COMMENTOID`)
  referenced from `WHERECLAUSEOID` of the ARM input or of the value level input are written
  as `def:WhereClauseDef` (several `SEQ` of one OID are combined as AND).
  A value level record with blank `WHERECLAUSEOID` (or an OID not found in `indat_wherecl`)
  keeps the previous logic: the where clause is built by parsing the OID
  (`WC_<VARIABLE>.<DOMAIN>.<VALUEVAR>.<VALUENAME>`).

#### Example

~~~sas
%meta2define(outfile=define.xml);
~~~

*//*** HELP END ***/

%MACRO meta2define(
    outfile          =
  , indat_header     = header
  , indat_datasets   = datasets
  , indat_variables  = variables
  , indat_valuelevel = valuelevel
  , indat_codes      = codes
  , indat_methods    = methods
  , indat_comment    = comments
  , indat_documents  = documents
  , indat_wherecl    = where_clauses
  , indat_arm        = analysis_results)
/ DES = 'Create Define XML out of information datasets';


    %LOCAL macro mversion _starttime macro_parameter_error;
    %LET macro    = &sysmacroname.;
    %LET mversion = 1.0;


    %IF (%QUOTE(&macro_parameter_error.) EQ %STR(1)) %THEN %RETURN;

    %LET _starttime = %SYSFUNC(datetime());
    %PUT - &macro.: Version &mversion started %SYSFUNC(date(),worddate.) %SYSFUNC(time(),hhmm.);

    %LOCAL l_opts ;
    %LET l_opts = %SYSFUNC(getoption(source,keyword))
                  %SYSFUNC(getoption(notes,keyword))
                  %SYSFUNC(getoption(fmterr,keyword));

    OPTIONS NONOTES NOSOURCE NOFMTERR;

    %LOCAL l_crf_leaf
           l_standard
           l_arm_ok
           l_arm_n
           l_wc_ok
           l_wc_n;
    %LET l_arm_n = 0;
    %LET l_wc_n  = 0;

%*;
%* check existence of required datasets;
%*;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_header.,1,%STR(%(%))))) = 0 OR %LENGTH(&indat_header.) = 0
    %THEN %DO;
        %PUT ERROR: - &macro.: Required dataset INDAT_HEADER = &indat_header has not been provided.;
        %PUT - &macro.: Macro terminates due to errors.;
        %GOTO end_macro;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_datasets.,1,%STR(%(%))))) = 0 OR %LENGTH(&indat_datasets.) = 0
    %THEN %DO;
        %PUT ERROR: - &macro.: Required dataset INDAT_DATASETS = &indat_datasets has not been provided.;
        %PUT - &macro.: Macro terminates due to errors.;
        %GOTO end_macro;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_variables,1,%STR(%(%))))) = 0 OR %LENGTH(&indat_variables) = 0
    %THEN %DO;
        %PUT ERROR: - &macro.: Required dataset INDAT_VARIABLES = &indat_variables has not been provided.;
        %PUT - &macro.: Macro terminates due to errors.;
        %GOTO end_macro;
    %END;

%*;
%* create optional datasets if not available with correct structure but empty content;
%*;

    %* if the parameters are not filled, use temporary datasets;
    %IF %LENGTH(&indat_valuelevel) = 0 %THEN %LET indat_valuelevel = _tmp_xml_vl;
    %IF %LENGTH(&indat_codes)      = 0 %THEN %LET indat_codes      = _tmp_xml_code;
    %IF %LENGTH(&indat_methods)    = 0 %THEN %LET indat_methods    = _tmp_xml_mt;
    %IF %LENGTH(&indat_comment)    = 0 %THEN %LET indat_comment    = _tmp_xml_cm;
    %IF %LENGTH(&indat_documents)  = 0 %THEN %LET indat_documents  = _tmp_xml_doc;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_valuelevel,1,%STR(%(%))))) = 0
    %THEN %DO;
        %PUT - &macro.: Optional dataset INDAT_VALUELEVEL = &indat_valuelevel is created empty.;

        DATA &indat_valuelevel;
            %definexml_attributes_for(valuelevel);
            SET _NULL_;
        RUN;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_codes,1,%STR(%(%))))) = 0
    %THEN %DO;
        %PUT - &macro.: Optional dataset INDAT_CODES = &indat_codes is created empty.;

        DATA &indat_codes;
            %definexml_attributes_for(codes);
            SET _NULL_;
        RUN;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_methods,1,%STR(%(%))))) = 0
    %THEN %DO;
        %PUT - &macro.: Optional dataset INDAT_METHODS = &indat_methods is created empty.;

        DATA &indat_methods;
            %definexml_attributes_for(methods);
            SET _NULL_;
        RUN;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_comment,1,%STR(%(%))))) = 0
    %THEN %DO;
        %PUT - &macro.: Optional dataset INDAT_COMMENT = &indat_comment is created empty.;

        DATA &indat_comment;
            %definexml_attributes_for(comments);
            SET _NULL_;
        RUN;
    %END;

    %IF %SYSFUNC(EXIST(%SCAN(&indat_documents,1,%STR(%(%))))) = 0
    %THEN %DO;
        %PUT - &macro.: Optional dataset INDAT_DOCUMENTS = &indat_documents is created empty.;

        DATA &indat_documents;
            %definexml_attributes_for(documents);
            SET _NULL_;
        RUN;
    %END;

%*;
%* parameter checks;
%*;

    %IF %LENGTH(&outfile) = 0
    %THEN %DO;
        %PUT ERROR: - &macro.: Required parameter OUTFILE must not be empty.;
        %PUT - &macro.: Macro terminates due to errors.;
        %GOTO end_macro;
    %END;

    %IF %UPCASE(%SCAN(&outfile,-1,.)) NE XML
    %THEN %DO;
        %LET outfile = &outfile..xml;
    %END;

%*;
%* read input datasets;
%* perform checks;
%*;

    %PUT - &macro.: Read and update input datasets.;

    DATA _header;
        %definexml_attributes_for(header);
        ATTRIB _std_without_ig FORMAT=$20.;
        SET &indat_header;
        KEEP fileoid studyoid studyname studydescription protocolname standard version schemalocation stylesheet originator _std_without_ig;
        %* update casing for STANDARD;
        IF      UPCASE(standard) = "ADAM-IG"
        THEN DO;
            standard = "ADaM-IG";
        END;
        ELSE IF UPCASE(standard) = "SDTM-IG"
        THEN DO;
            standard = "SDTM-IG";
        END;
        ELSE IF UPCASE(standard) = "SEND"
        THEN DO;
            standard = "SEND-IG";
        END;
        ELSE DO;
            PUT "WAR" "NING: &macro - Check STANDARD value in header - in most cases it should be ADaM-IG, SDTM-IG or SEND-IG";
        END;
        _std_without_ig = SCAN(standard,1,"-");
        CALL SYMPUTX('l_standard',_std_without_ig);
    RUN;

    DATA _datasets(RENAME=(comment = documentation domain = name));
        %definexml_attributes_for(datasets);

        SET &indat_datasets;
        KEEP domain description class structure purpose archivelocation archivelocationid repeating isreferencedata comment ordid archivelocation;
        archivelocationid = archivelocation;
        IF INDEX(archivelocationid,"/") > 0 THEN archivelocationid = SCAN(archivelocationid,-1,'/');
    RUN;

    DATA _variables;
        %definexml_attributes_for(variables);
        SET &indat_variables;
        KEEP domain varnum variable label keysequence type length significantdigits origin crfpage predecessor displayformat
             computationmethodoid codelistname mandatory valuelistoid comment;
        %* check that LENGTH is not missing;
        IF MISSING(length) and type in ('float' 'integer' 'text')
           THEN PUT "WARNING: &macro - LENGTH must not be missing in data %UPCASE(&indat_variables.): " domain variable;
        %* check mandatory must either be NO or YES.;
        IF UPCASE(mandatory) NOT IN ("NO","YES")
           THEN PUT "WARNING: &macro - MANDATORY must be NO/YES in data %UPCASE(&indat_variables.): " domain variable;
    RUN;

    DATA _valuelevel;
        %definexml_attributes_for(valuelevel);
        SET &indat_valuelevel;
        KEEP valuelistoid valueorder valuename itemoid whereclauseoid type length origin crfpage predecessor computationmethodoid
             codelistname significantdigits displayformat mandatory description comment;
    RUN;

    DATA _codes;
        %definexml_attributes_for(codes);
        SET &indat_codes;
        KEEP codelistname codelistlabel rank code codedvalue extendedvalue_ny translated type codelistdictionary codelistversion
             decoded oid_postfix;
    RUN;

    DATA _methods;
        %definexml_attributes_for(methods);
        SET &indat_methods;
        KEEP computationmethodoid computationmethodname computationmethodtype description pdfleaf pdfpage pdfdestination;
    RUN;

    DATA _comment;
        %definexml_attributes_for(comments);
        SET &indat_comment;
        KEEP commentoid description pdfleaf pdfpage pdfdestination;
    RUN;

    DATA _documents;
        %definexml_attributes_for(documents);
        SET &indat_documents.;
        KEEP pdfleaf pdflink pdftitle annotatedcrf;
    RUN;

%*;
%* Analysis Results Metadata (ARM) and where clauses used by ARM;
%*;

    %LET l_arm_ok = 0;
    %IF %LENGTH(&indat_arm) > 0 %THEN %LET l_arm_ok = %SYSFUNC(EXIST(%SCAN(&indat_arm,1,%STR(%(%)))));

    %IF &l_arm_ok. %THEN %DO;

        %* one record per analysis dataset, blank DISPLAYID and RESULTNAME continue the previous analysis result;
        DATA _arm0;
            LENGTH displayid $200 displayname $1000 resultname $1000 reason $200 purpose $200 paramcd $200
                   analysisvariables $2000 analysisdataset $200 whereclauseoid $200 documentation $2000
                   refleafid $200 context $200 programmingcode $8000 programleafid $200;
            LENGTH c_displayid $200 c_displayname $1000 c_resultname $1000 c_reason $200 c_purpose $200
                   c_paramcd $200 c_pds $200 c_documentation $2000 c_refleafid $200 c_context $200
                   c_programmingcode $8000 c_programleafid $200;
            LENGTH paramds $200;
            RETAIN dispno resno rowno 0;
            RETAIN c_:;
            SET &indat_arm;
            FORMAT _CHARACTER_;
            KEEP dispno resno rowno displayid displayname resultname reason purpose paramcd paramds
                 analysisvariables analysisdataset whereclauseoid documentation refleafid context
                 programmingcode programleafid;

            analysisdataset = UPCASE(STRIP(analysisdataset));
            IF MISSING(analysisdataset)
            THEN DO;
                IF NOT MISSING(displayid) OR NOT MISSING(resultname)
                THEN PUT "WAR" "NING: &macro - ANALYSISDATASET is missing in " "%UPCASE(&indat_arm.): " displayid resultname;
                DELETE;
            END;

            _new = 0;
            IF NOT MISSING(displayid) AND displayid NE c_displayid
            THEN DO;
                dispno + 1;
                resno = 0;
                c_displayid = displayid;
                c_displayname = displayname;
                _new = 1;
            END;
            ELSE IF dispno = 0
            THEN DO;
                PUT "WAR" "NING: &macro - DISPLAYID is missing in the first record of %UPCASE(&indat_arm.): " analysisdataset;
                DELETE;
            END;

            IF _new OR NOT MISSING(resultname)
            THEN DO;
                resno + 1;
                c_resultname = resultname;
                c_reason = reason;
                c_purpose = purpose;
                c_paramcd = paramcd;
                c_pds = analysisdataset;
                c_documentation = documentation;
                c_refleafid = refleafid;
                c_context = context;
                c_programmingcode = programmingcode;
                c_programleafid = programleafid;
            END;
            rowno + 1;

            displayid = c_displayid;
            displayname = c_displayname;
            resultname = c_resultname;
            reason = c_reason;
            purpose = c_purpose;
            paramcd = c_paramcd;
            paramds = c_pds;
            documentation = c_documentation;
            refleafid = c_refleafid;
            context = c_context;
            programmingcode = c_programmingcode;
            programleafid = c_programleafid;
        RUN;

        %* flag the leaf references that exist in DOCUMENTS;
        PROC SQL NOPRINT;
            CREATE TABLE _arm AS
            SELECT a.*,
                   (b.pdfleaf IS NOT NULL) AS disp_leaf,
                   (c.pdfleaf IS NOT NULL) AS ref_leaf,
                   (d.pdfleaf IS NOT NULL) AS prg_leaf
            FROM _arm0 a
                 LEFT JOIN (SELECT DISTINCT pdfleaf FROM _documents) b ON a.displayid = b.pdfleaf
                 LEFT JOIN (SELECT DISTINCT pdfleaf FROM _documents) c ON a.refleafid = c.pdfleaf
                 LEFT JOIN (SELECT DISTINCT pdfleaf FROM _documents) d ON a.programleafid = d.pdfleaf
            ORDER BY a.dispno, a.resno, a.rowno;
            SELECT COUNT(*) INTO :l_arm_n TRIMMED FROM _arm;
        QUIT;

    %END;
    %ELSE %DO;
        DATA _arm0;
            LENGTH whereclauseoid $200;
            STOP;
        RUN;
    %END;

    %* where clause definitions of the WHERE_CLAUSES sheet (used by value level and ARM);
    %LET l_wc_ok = 0;
    %IF %LENGTH(&indat_wherecl) > 0 %THEN %LET l_wc_ok = %SYSFUNC(EXIST(%SCAN(&indat_wherecl,1,%STR(%(%)))));

    %IF &l_wc_ok. %THEN %DO;
        DATA _wc0;
            LENGTH whereclauseoid $200 softhard $20 itemoid $200 comparator $20 values $2000 commentoid $200;
            SET &indat_wherecl;
            FORMAT _CHARACTER_;
            KEEP whereclauseoid softhard itemoid comparator values commentoid _seq;
            _seq = INPUT(STRIP(VVALUE(seq)), ?? best32.);
        RUN;
    %END;
    %ELSE %DO;
        DATA _wc0;
            LENGTH whereclauseoid $200 softhard $20 itemoid $200 comparator $20 values $2000 commentoid $200;
            LENGTH _seq 8;
            STOP;
        RUN;
    %END;

    %* only where clauses referenced by value level or ARM are written;
    %* value level records without WHERECLAUSEOID (or with an OID not in WHERE_CLAUSES) keep the OID-parsing logic;
    PROC SQL NOPRINT;
        CREATE TABLE _wc AS
        SELECT * FROM _wc0
        WHERE whereclauseoid IN (SELECT whereclauseoid FROM _valuelevel WHERE NOT MISSING(whereclauseoid))
           OR whereclauseoid IN (SELECT whereclauseoid FROM _arm0 WHERE NOT MISSING(whereclauseoid))
        ORDER BY whereclauseoid, _seq;
        SELECT COUNT(*) INTO :l_wc_n TRIMMED FROM _wc;
        CREATE TABLE _wc_miss AS
        SELECT DISTINCT whereclauseoid FROM _arm0
        WHERE NOT MISSING(whereclauseoid)
          AND whereclauseoid NOT IN (SELECT whereclauseoid FROM _wc0);
        CREATE TABLE _valuelevel2 AS
        SELECT a.*, (a.whereclauseoid IN (SELECT whereclauseoid FROM _wc0)) AS _insheet
        FROM _valuelevel a;
    QUIT;

    DATA _valuelevel;
        SET _valuelevel2;
    RUN;

    DATA _NULL_;
        SET _wc_miss;
        PUT "WAR" "NING: &macro - WHERECLAUSEOID " whereclauseoid "used in ARM is not defined in %UPCASE(&indat_wherecl.).";
    RUN;

    %IF &l_arm_n. > 0 %THEN %DO;
        %definexml_quote_xml(data=_arm       );
    %END;
    %definexml_quote_xml(data=_wc        );
    %definexml_quote_xml(data=_header    );
    %definexml_quote_xml(data=_datasets  );
    %definexml_quote_xml(data=_variables );
    %definexml_quote_xml(data=_valuelevel);
    %definexml_quote_xml(data=_codes     );
    %definexml_quote_xml(data=_methods   );
    %definexml_quote_xml(data=_comment   );
    %definexml_quote_xml(data=_documents );

%*;
%* apply additional settings;
%*;

    %LOCAL l_file;
    %LET l_file = %SCAN(&outfile,-1,/);
    FILENAME output "&outfile" encoding="UTF-8";

    PROC SQL NOPRINT;
        SELECT PDFLEAF INTO :l_crf_leaf FROM _documents WHERE annotatedcrf = 1;
    QUIT;
    %LET l_crf_leaf = &l_crf_leaf;  %* remove blanks at the end;

%*;
%* Create TOC dataset containing information from DATASETS and VARIABLES;
%*;

    PROC SORT DATA=_datasets; BY name; RUN;

    PROC SQL NOPRINT;
        CREATE TABLE _toc_inf AS
               SELECT a.*, b.* FROM _datasets A, _variables B
               WHERE A.name = B.domain;
    QUIT;

    DATA _toc_inf;
        SET _toc_inf;

        ATTRIB oid FORMAT=$200.;
        ATTRIB itemoid FORMAT=$200.;
        oid = STRIP(name);
        itemoid = STRIP(name) || "." || STRIP(variable);
    RUN;

%*;
%* Create XML;
%*;

    %PUT - &macro.: Create XML file.;


****************************************************************************************;
* create HEADER information;
****************************************************************************************;

    DATA _NULL_;
        FILE output lrecl=2000  encoding="UTF-8" NOTITLES NOFOOTNOTES;
        ATTRIB line FORMAT=$200.;
        ATTRIB _xmlns FORMAT=$200.;
        SET _header;
        _xmlns = SCAN(schemalocation,1,' ');

        * head information;
        PUT '<?xml version="1.0" encoding="UTF-8"?>';
        PUT '<?xml-stylesheet type="text/xsl" href="' stylesheet +(-1) '"?>';

 /*       PUT "<!-- ********************************************************************************** -->";
        line = "<!-- File: &l_file" || REPEAT(' ',76 - LENGTH("&l_file")) || "-->";
        PUT line;
        line = "<!-- Author: &sysuserid" || REPEAT(' ',74 - LENGTH("&sysuserid")) || "-->";
        PUT line;
        PUT "<!-- Description: This is the define.xml for a study                                    -->";
        PUT "<!-- ********************************************************************************** -->";
*/

        PUT @1 '<ODM';
        PUT @3 'xmlns="' _xmlns +(-1) '"';
        PUT @3 'xmlns:xlink="http://www.w3.org/1999/xlink"';
        PUT @3 'xmlns:def="http://www.cdisc.org/ns/def/v2.0"';
        %IF &l_arm_n. > 0 %THEN %DO;
            PUT @3 'xmlns:arm="http://www.cdisc.org/ns/arm/v1.0"';
        %END;
        IF NOT MISSING(schemalocation)
        THEN DO;
            PUT @3 'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"';
            PUT @3 'xsi:schemaLocation="' schemalocation +(-1) '"';
        END;
        PUT @3 'ODMVersion="1.3.2"';
        PUT @3 'FileOID="'  fileoid +(-1) '"';
        PUT @3 'FileType="Snapshot"';
        line = "CreationDateTime=""" || PUT(datetime(),E8601DT.) || '"';
        PUT @3 line;


        PUT @3 'Originator="' originator +(-1) '"' /
            @3 'SourceSystem="SAS Macro meta2define"' /
            @3 "SourceSystemVersion=""&mversion"">" /
            @3 '<Study OID="' studyoid +(-1) '">' /
            @3 '<GlobalVariables>' /
            @5 '<StudyName>' studyname +(-1) '</StudyName>' /
            @5 '<StudyDescription>' studydescription +(-1) '</StudyDescription>' /
            @5 '<ProtocolName>' protocolname +(-1) '</ProtocolName>' /
            @3 '</GlobalVariables>' /
            @3 '<MetaDataVersion OID="CDISC.' _std_without_ig +(-1) '.' version +(-1) '"' /
            @5 'Name="' studyname +(-1) ', Data Definitions"' /
            @5 'Description="' studyname +(-1) ', Data Definitions"' /
            @5 'def:DefineVersion="2.0.0"' /
            @5 'def:StandardName="' standard +(-1) '"'/
            @5 'def:StandardVersion="' version +(-1) '">';
        IF UPCASE(standard) = "SDTM-IG" THEN
        DO;
            PUT @5 '<def:AnnotatedCRF>' /
                @7 "<def:DocumentRef leafID=""&l_crf_leaf""/>" /
                @5 '</def:AnnotatedCRF>';
        END;
        PUT @5 '<def:SupplementalDoc>';
        DO UNTIL (lobs);
            SET _documents (WHERE=(annotatedcrf NE 1)) END=lobs;
            PUT @7 '<def:DocumentRef leafID="' pdfleaf +(-1) '"/>';
        END;
        PUT @5 '</def:SupplementalDoc>';
    RUN;

****************************************************************************************;
* VALUE LEVEL detail information (def:ValueListDef);
****************************************************************************************;

    PROC SORT DATA=_valuelevel;
        BY valuelistoid itemoid;
    RUN;

    DATA _NULL_;
        SET _valuelevel END=eof;
        BY valuelistoid;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ******************************************* -->" /
                @5 "<!-- VALUE LEVEL LIST DEFINITION INFORMATION  ** -->" /
                @5 "<!-- ******************************************* -->";
        END;
        IF FIRST.valuelistoid
           THEN PUT @5 '<def:ValueListDef OID="' valuelistoid +(-1) '">';

        PUT @7 '<ItemRef ItemOID="' itemoid +(-1) '"' /
            @16 'OrderNumber="' valueorder +(-1) '"' /
            @16 'Mandatory="' mandatory +(-1) '"' ;
        IF computationmethodoid NE ''
            THEN PUT @16 'MethodOID="' computationmethodoid +(-1) '"';
        PUT @16 '>' /
            @9 '<def:WhereClauseRef WhereClauseOID="' whereclauseoid +(-1) '"/>' /
            @7 '</ItemRef>';

        IF LAST.valuelistoid
           THEN PUT @5 '</def:ValueListDef>';
    RUN;

****************************************************************************************;
* VALUE LEVEL WHERE CLAUSE information (def:WhereClauseDef);
****************************************************************************************;

    DATA _NULL_;
        SET _valuelevel END=eof;
        BY valuelistoid itemoid;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";

        * where clauses defined in the WHERE_CLAUSES sheet are written separately;
        IF _insheet THEN DELETE;

        ATTRIB varval FORMAT=$200.;
        ATTRIB varcat FORMAT=$200.;

        * support of missing values, either using nothing or MISSING;
        whereclauseoid = TRANWRD(whereclauseoid,'..','. .');

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ***************************************************** -->" /
                @5 "<!-- VALUE LEVEL WHERE CLAUSE DEFINITION INFORMATION    ** -->" /
                @5 "<!-- ***************************************************** -->";
        END;

        IF FIRST.itemoid
           THEN PUT @5 '<def:WhereClauseDef OID="' whereclauseoid +(-1) '">';

        DO _i = 3 TO COUNTW(whereclauseoid,'.') -1 BY 2;
            varcat = COMPRESS('IT.' || SCAN(whereclauseoid,2,'.') || '.' ||
                     SCAN(whereclauseoid, _i , '.'));
            varval = COMPRESS(SCAN(whereclauseoid, _i + 1, '.'));
            IF varval = "MISSING" THEN varval = "";
            PUT @7 '<RangeCheck SoftHard="Soft" def:ItemOID="' varcat +(-1) '" Comparator="EQ">' /
                @11 '<CheckValue>' varval +(-1) '</CheckValue>' /
                @7 '</RangeCheck>';
        END;

        IF LAST.itemoid
           THEN PUT @5 '</def:WhereClauseDef>';
    RUN;

%*;
%* WHERE CLAUSES defined in the WHERE_CLAUSES sheet (def:WhereClauseDef);
%*;
%IF &l_wc_n. > 0 %THEN %DO;

    DATA _NULL_;
        SET _wc END=eof;
        BY whereclauseoid;
        FILE output MOD LRECL=32767 ENCODING="UTF-8";

        ATTRIB _cmp FORMAT=$20. _sh FORMAT=$20. _val FORMAT=$2000.;

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ***************************************************** -->" /
                @5 "<!-- WHERE CLAUSE DEFINITION INFORMATION (WHERE_CLAUSES) -->" /
                @5 "<!-- ***************************************************** -->";
        END;

        IF FIRST.whereclauseoid
        THEN DO;
            IF NOT MISSING(commentoid)
            THEN PUT @5 '<def:WhereClauseDef OID="' whereclauseoid +(-1) '" def:CommentOID="' commentoid +(-1) '">';
            ELSE PUT @5 '<def:WhereClauseDef OID="' whereclauseoid +(-1) '">';
        END;

        _cmp = UPCASE(COALESCEC(STRIP(comparator),'EQ'));
        _sh  = COALESCEC(STRIP(softhard),'Soft');
        PUT @7 '<RangeCheck SoftHard="' _sh +(-1) '" def:ItemOID="IT.' itemoid +(-1) '" Comparator="' _cmp +(-1) '">';
        IF _cmp IN ('IN' 'NOTIN')
        THEN DO _i = 1 TO COUNTW(values,',','m');
            _val = STRIP(SCAN(values,_i,',','m'));
            PUT @9 '<CheckValue>' _val +(-1) '</CheckValue>';
        END;
        ELSE IF _cmp NOT IN ('ISNULL' 'NOTNULL') /* no CheckValue for these */
        THEN DO;
            _val = STRIP(values);
            PUT @9 '<CheckValue>' _val +(-1) '</CheckValue>';
        END;
        PUT @7 '</RangeCheck>';

        IF LAST.whereclauseoid
           THEN PUT @5 '</def:WhereClauseDef>';
    RUN;

%END;

****************************************************************************************;
* create DATASET information for TOC (ItemGroupDef);
****************************************************************************************;

    PROC SORT DATA=_toc_inf; BY ordid name; RUN;

    DATA _NULL_;
        FILE output mod lrecl=2000  encoding="UTF-8";

        SET _toc_inf;
        BY ordid name;

        IF FIRST.ordid
        THEN DO;
            PUT @5 "<!-- ******************************************* -->" /
                @5 "<!-- " oid @25 "ItemGroupDef INFORMATION *** -->" /
                @5 "<!-- ******************************************* -->" /
                @5 '<ItemGroupDef OID="IG.' oid +(-1) '"';
            %IF &l_standard. = SDTM
            %THEN %DO;
                PUT @7 'Domain="' name +(-1) '"';
            %END;
            PUT @7 'Name="' name +(-1) '"' /
                @7 'Repeating="' repeating +(-1) '"' /
                @7 'IsReferenceData="' isreferencedata +(-1) '"' /
                @7 'SASDatasetName="' name +(-1) '"' /
                @7 'Purpose="' purpose +(-1) '"' /
                @7 'def:Structure="' structure +(-1) '"' /
                @7 'def:Class="' class +(-1) '"' /
                @7 'def:CommentOID="' documentation +(-1) '"' /
                @7 'def:ArchiveLocationID="LF.' archivelocationid +(-1) '">';
            PUT @7 '<Description>' /
                @7 '<TranslatedText xml:lang="en">' description +(-1) '</TranslatedText>' /
                @7 '</Description>';
        END;

        PUT @7 '<ItemRef ItemOID="IT.' itemoid +(-1) '"' /
            @9 'OrderNumber="' varnum +(-1) '"' /
            @9 'Mandatory="' mandatory +(-1) '"';
        IF keysequence NE ' '
        THEN DO;
            PUT @9 'KeySequence="' keysequence +(-1) '"';
        END;
        IF computationmethodoid NE ' '
        THEN DO;
            PUT @9 'MethodOID="' computationmethodoid +(-1) '"';
        END;
        PUT @7 '/>';

        IF LAST.ordid
        THEN DO;
            PUT @7 "<!-- **************************************************** -->" /
                @7 "<!-- def:leaf details for hypertext linking the dataset -->" /
                @7 "<!-- **************************************************** -->" /
                @7 '<def:leaf ID="LF.' archivelocationid +(-1) '" xlink:href="' archivelocation +(-1) '.xpt">' /
                @9 '<def:title>' archivelocation +(-1) '.xpt </def:title>' /
                @7 '</def:leaf>' /
                @5 '</ItemGroupDef>';
        END;
    RUN;

****************************************************************************************;
* create VARIABLES information (ItemDef);
****************************************************************************************;

    DATA _NULL_;
        SET _toc_inf END=eof;

        FILE output mod lrecl=2000  encoding="UTF-8";

        IF _N_ = 1 THEN
        PUT @5 "<!-- ************************************************************ -->" /
            @5 "<!-- The details of each variable is here for all domains -->" /
            @5 "<!-- ************************************************************ -->" ;
        PUT @5 '<ItemDef OID="IT.' itemoid +(-1) '"' /
            @7 'Name="' variable +(-1) '"' /
            @7 'DataType="' type +(-1) '"' ;
        IF type IN ('float' 'integer' 'text')
           THEN PUT @7 'Length="' length +(-1) '"';
        PUT @7 'SASFieldName="' variable +(-1) '"' ;
        IF significantdigits NE ''
           THEN PUT @7 'SignificantDigits="' significantdigits +(-1) '"';
        IF displayformat NE ''
           THEN PUT @7 'def:DisplayFormat="' displayformat +(-1) '"';
        IF comment NE ''
           THEN PUT @7 'def:CommentOID="' comment +(-1) '"';
        PUT @5 '>';
        PUT @7 '<Description>' /
            @7 '<TranslatedText xml:lang="en">' label +(-1) '</TranslatedText>' /
            @7 '</Description>';
        IF codelistname NE ''
           THEN PUT @7 '<CodeListRef CodeListOID="CL.' codelistname +(-1) '"/>';
        PUT @7 '<def:Origin Type="' origin +(-1) '"' /;
        IF UPCASE(origin) = "CRF"
        THEN DO;
            PUT @7 '>' /
                @9 "<def:DocumentRef leafID=""&l_crf_leaf"">" /
                @11 '<def:PDFPageRef PageRefs=" ' crfpage +(-1)'" Type="PhysicalRef"/>' /
                @9 '</def:DocumentRef>' /
                @7 '</def:Origin>' /;
        END;
        ELSE IF UPCASE(origin) = "PREDECESSOR"
        THEN DO;
            PUT @7  '>' /
                @9  '<Description>' /
                @11 '<TranslatedText xml:lang="en">' predecessor +(-1) '</TranslatedText>' /
                @9  '</Description>' /
                @7  '</def:Origin>' /;
        END;
        ELSE DO;
            PUT @7 '/>' ;
        END;
        IF valuelistoid NE ''
           THEN PUT @7 '<def:ValueListRef ValueListOID="' valuelistoid +(-1) '"/>';
        PUT @5 '</ItemDef>';
    RUN;

****************************************************************************************;
* create general VALUE LEVEL information (ItemDef);
****************************************************************************************;

    DATA _NULL_;
        SET _valuelevel END=eof;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";
        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ************************************************************ -->" /
                @5 "<!-- The details of value level items are here                    -->" /
                @5 "<!-- ************************************************************ -->" ;
        END;
        PUT @5 '<ItemDef OID="' itemoid +(-1) '"' /
            @7 'Name="' valuename +(-1) '"' /
            @7 'SASFieldName="' valuename +(-1) '"' /
            @7 'DataType="' type +(-1) '"' /
            @7 'Length="' length +(-1) '"';
        IF significantdigits NE ''
           THEN PUT @7 'SignificantDigits="' significantdigits +(-1) '"';
        IF displayformat NE ''
           THEN PUT @7 'def:DisplayFormat="' displayformat +(-1) '"';
        IF comment NE ''
           THEN PUT @7 'def:CommentOID="' comment +(-1) '"';
        PUT @5 '>';
        IF description NE ' '
        THEN DO;
            PUT @7 '<Description>' /
                @7 '<TranslatedText xml:lang="en">' description +(-1) '</TranslatedText>' /
                @7 '</Description>';
        END;
        IF codelistname NE ''
           THEN PUT @7 '<CodeListRef CodeListOID="CL.' codelistname +(-1) '"/>';
        PUT @7 '<def:Origin Type="' origin +(-1) '"' /;
        IF UPCASE(origin) = "CRF"
        THEN DO;
            PUT @7 '>' /
                @9 "<def:DocumentRef leafID=""&l_crf_leaf"">" /
                @11 '<def:PDFPageRef PageRefs=" ' crfpage +(-1)'" Type="PhysicalRef"/>' /
                @9 '</def:DocumentRef>' /
                @7 '</def:Origin>' /;
        END;
        ELSE IF UPCASE(origin) = "PREDECESSOR"
        THEN DO;
            PUT @7  '>' /
                @9  '<Description>' /
                @11 '<TranslatedText xml:lang="en">' predecessor +(-1) '</TranslatedText>' /
                @9  '</Description>' /
                @7  '</def:Origin>' /;
        END;
        ELSE DO;
            PUT @7 '/>' ;
        END;
        PUT @5 '</ItemDef>';
    RUN;


****************************************************************************************;
* CODELIST items (CodeList);
****************************************************************************************;

    PROC SORT DATA=_codes;
        BY codelistname rank;
    RUN;

    DATA _NULL_;
        SET _codes END=eof;
        BY codelistname rank;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ************************************************************ -->" /
                @5 "<!-- Codelists are presented below                                -->" /
                @5 "<!-- ************************************************************ -->" ;
        END;

        IF FIRST.codelistname
        THEN DO;
            IF NOT MISSING(OID_Postfix)
                THEN PUT @5 '<CodeList OID="CL.' codelistname +(-1) '.' oid_postfix + (-1) '"';
                ELSE PUT @5 '<CodeList OID="CL.' codelistname +(-1) '"';
            PUT @7 'Name="' codelistlabel +(-1) '"' /
                @7 'DataType="' type +(-1)'">';
        END;

        **** output codelists that are not external dictionaries;
        IF codelistdictionary = ''
        THEN DO;
            IF UPCASE(decoded) NE 'YES'
            THEN DO;
                PUT @7 '<EnumeratedItem CodedValue="' codedvalue +(-1) '"' @;
                IF rank NE .                               THEN PUT ' OrderNumber="' rank +(-1) '"' @;
                IF UPCASE(extendedvalue_ny) IN ('Y','YES') THEN PUT ' def:ExtendedValue="Yes"' @;
                PUT '>';

                IF code NE ' '
                    THEN PUT @7 '<Alias Name="' code +(-1) '" Context="nci:ExtCodeID"/>';
                PUT @7 '</EnumeratedItem>';
            END;
            ELSE DO;
                PUT @7 '<CodeListItem CodedValue="' codedvalue +(-1) '"' @;
                IF rank NE .                               THEN PUT ' OrderNumber="' rank +(-1) '"' @;
                IF UPCASE(extendedvalue_ny) IN ('Y','YES') THEN PUT ' def:ExtendedValue="Yes"' @;
                PUT '>';

                PUT @9 '<Decode>' /
                    @11 '<TranslatedText>' translated +(-1) '</TranslatedText>' /
                    @9 '</Decode>' ;
                IF code NE ' '
                   THEN PUT @7 '<Alias Name="' code +(-1) '" Context="nci:ExtCodeID"/>';
                PUT @7 '</CodeListItem>';
            END;
            IF codelist NE ' '
               THEN PUT @7 '<Alias Name="' codelist +(-1) '" Context="nci:ExtCodeID"/>';
        END;

        **** output codelists that are pointers to external codelists;
        ELSE DO;
            IF codelistdictionary NE ''
            THEN DO;
                PUT @7 '<ExternalCodeList Dictionary="' codelistdictionary +(-1)
                       '" Version="' codelistversion +(-1) '"/>';
            END;
        END;

        IF LAST.codelistname
           THEN PUT @5 '</CodeList>';
    RUN;

****************************************************************************************;
* COMPUTATIONAL MEHTODS (MethodDef);
****************************************************************************************;

    DATA _NULL_;
        SET _methods END=eof;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ******************************************* -->" /
                @5 "<!-- COMPUTATIONAL METHOD INFORMATION *** -->" /
                @5 "<!-- ******************************************* -->";
        END;

        PUT @5  '<MethodDef OID="' computationmethodoid +(-1) '"'/
            @16 'Name="' computationmethodname +(-1) '"' /
            @16 'Type="' computationmethodtype +(-1)'">' /
            @7  '<Description>' /
            @7  '<TranslatedText xml:lang="en">' description +(-1) '</TranslatedText>' /
            @7  '</Description>';
        IF NOT MISSING(pdfleaf)
        THEN DO;
            PUT @7 '<def:DocumentRef leafID="' pdfleaf +(-1) '">';
            IF NOT MISSING(pdfpage)
            THEN DO;
                PUT @9 '<def:PDFPageRef PageRefs="' pdfpage +(-1) '" Type="PhysicalRef"/>';
            END;
            ELSE IF NOT MISSING(pdfdestination)
            THEN DO;
                PUT @9 '<def:PDFPageRef PageRefs="' pdfdestination +(-1) '" Type="NamedDestination"/>';
            END;
            PUT @7 '</def:DocumentRef>';
        END;
        PUT @5 '</MethodDef>';
    RUN;

****************************************************************************************;
* COMMENTS (def:CommentDef);
****************************************************************************************;

    DATA _NULL_;
        SET _comment END=eof;
        FILE output MOD LRECL=2000  ENCODING="UTF-8";

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ******************************* -->" /
                @5 "<!-- COMMENTS INFORMATION *** -->" /
                @5 "<!-- ******************************** -->";
        END;

        PUT @5 '<def:CommentDef OID="' commentoid +(-1) '">'/
            @7 '<Description>' /
            @7 '<TranslatedText xml:lang="en">' description +(-1) '</TranslatedText>' /
            @7 '</Description>';
        IF NOT MISSING(pdfleaf)
        THEN DO;
            PUT @7 '<def:DocumentRef leafID="' pdfleaf +(-1) '">';
            IF NOT MISSING(pdfpage)
            THEN DO;
                PUT @9 '<def:PDFPageRef PageRefs="' pdfpage +(-1) '" Type="PhysicalRef"/>';
            END;
            ELSE IF NOT MISSING(pdfdestination)
            THEN DO;
                PUT @9 '<def:PDFPageRef PageRefs="' pdfdestination +(-1) '" Type="NamedDestination"/>';
            END;
            PUT @7 '</def:DocumentRef>';
        END;
        PUT @5 '</def:CommentDef>';
    RUN;

****************************************************************************************;
* define leaves (def:leaf);
****************************************************************************************;

    DATA _NULL_;
        FILE output mod lrecl=2000  encoding="UTF-8";

        SET _documents;

        PUT @5 '<def:leaf ID="' pdfleaf +(-1) '" xlink:href="' pdflink +(-1) '">' /
            @7 '<def:title>' pdftitle +(-1) '</def:title>' /
            @5 '</def:leaf>';
    RUN;

****************************************************************************************;
* Analysis Results Metadata (arm:AnalysisResultDisplays);
****************************************************************************************;

%IF &l_arm_n. > 0 %THEN %DO;

    DATA _NULL_;
        SET _arm END=eof;
        BY dispno resno;
        FILE output MOD LRECL=32767 ENCODING="UTF-8";

        ATTRIB _id FORMAT=$200. _rn FORMAT=$20. _v FORMAT=$200. _pds FORMAT=$200.;

        IF _N_ = 1
        THEN DO;
            PUT @5 "<!-- ******************************************* -->" /
                @5 "<!-- ANALYSIS RESULTS METADATA INFORMATION    ** -->" /
                @5 "<!-- ******************************************* -->" /
                @5 "<arm:AnalysisResultDisplays>";
        END;

        _id = TRANSLATE(STRIP(displayid),'_',' ');
        _rn = STRIP(PUT(resno,8.));

        IF FIRST.dispno
        THEN DO;
            PUT @7 '<arm:ResultDisplay OID="RD.' _id +(-1) '" Name="' displayid +(-1) '">' /
                @9 '<Description>' /
                @11 '<TranslatedText xml:lang="en">' displayname +(-1) '</TranslatedText>' /
                @9 '</Description>';
            IF disp_leaf
            THEN PUT @9 '<def:DocumentRef leafID="' displayid +(-1) '"/>';
        END;

        IF FIRST.resno
        THEN DO;
            PUT @9 '<arm:AnalysisResult OID="AR.' _id +(-1) '.' _rn +(-1) '"';
            IF NOT MISSING(paramcd)
            THEN DO;
                _pds = paramds;
                PUT @11 'ParameterOID="IT.' _pds +(-1) '.PARAMCD"';
            END;
            IF NOT MISSING(reason)  THEN PUT @11 'AnalysisReason="' reason +(-1) '"';
            IF NOT MISSING(purpose) THEN PUT @11 'AnalysisPurpose="' purpose +(-1) '"';
            PUT @11 '>' /
                @11 '<Description>' /
                @13 '<TranslatedText xml:lang="en">' resultname +(-1) '</TranslatedText>' /
                @11 '</Description>' /
                @11 '<arm:AnalysisDatasets>';
        END;

        PUT @13 '<arm:AnalysisDataset ItemGroupOID="IG.' analysisdataset +(-1) '">';
        IF NOT MISSING(whereclauseoid)
        THEN PUT @15 '<def:WhereClauseRef WhereClauseOID="' whereclauseoid +(-1) '"/>';
        DO _i = 1 TO COUNTW(analysisvariables,',;','m');
            _v = COMPRESS(SCAN(analysisvariables,_i,',;','m'));
            IF NOT MISSING(_v)
            THEN PUT @15 '<arm:AnalysisVariable ItemOID="IT.' analysisdataset +(-1) '.' _v +(-1) '"/>';
        END;
        PUT @13 '</arm:AnalysisDataset>';

        IF LAST.resno
        THEN DO;
            PUT @11 '</arm:AnalysisDatasets>';
            IF NOT MISSING(documentation) OR ref_leaf
            THEN DO;
                PUT @11 '<arm:Documentation>';
                IF NOT MISSING(documentation)
                THEN PUT @13 '<Description>' /
                         @15 '<TranslatedText xml:lang="en">' documentation +(-1) '</TranslatedText>' /
                         @13 '</Description>';
                IF ref_leaf
                THEN PUT @13 '<def:DocumentRef leafID="' refleafid +(-1) '"/>';
                PUT @11 '</arm:Documentation>';
            END;
            IF NOT MISSING(programmingcode) OR prg_leaf
            THEN DO;
                IF NOT MISSING(context)
                THEN PUT @11 '<arm:ProgrammingCode Context="' context +(-1) '">';
                ELSE PUT @11 '<arm:ProgrammingCode>';
                IF NOT MISSING(programmingcode)
                THEN PUT @13 '<arm:Code>' programmingcode +(-1) '</arm:Code>';
                IF prg_leaf
                THEN PUT @13 '<def:DocumentRef leafID="' programleafid +(-1) '"/>';
                PUT @11 '</arm:ProgrammingCode>';
            END;
            PUT @9 '</arm:AnalysisResult>';
        END;

        IF LAST.dispno
           THEN PUT @7 '</arm:ResultDisplay>';

        IF eof
           THEN PUT @5 '</arm:AnalysisResultDisplays>';
    RUN;

%END;

****************************************************************************************;
* close definitions;
****************************************************************************************;

    DATA _NULL_;
        FILE output mod lrecl=2000  encoding="UTF-8";

        PUT @5 '</MetaDataVersion>';
        PUT @3 '</Study>';
        PUT "</ODM>";
    RUN;

%*;
%* Reset, clean-up and finish;
%*;

%end_macro:;

    PROC DATASETS NOLIST NOWARN;
        DELETE _codes _comment _datasets _documents _header
               _methods _tmp _toc_inf _valuelevel _variables
               _arm0 _arm _wc0 _wc _wc_miss _valuelevel2
               _tmp_xml_vl _tmp_xml_code _tmp_xml_mt _tmp_xml_cm _tmp_xml_doc;
    QUIT;

    OPTIONS &l_opts.;

    %PUT - &macro.: version &mversion terminated. Runtime: %SYSFUNC(putn(%SYSFUNC(datetime())-&_starttime., F12.2)) seconds!;

%MEND meta2define;

