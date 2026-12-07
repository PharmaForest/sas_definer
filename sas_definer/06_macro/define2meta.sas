/*** HELP START ***//*

### Macro `%define2meta()`

Reads a Define-XML file with the XML LIBNAME engine (XMLV2) and the XMLMap files
in `addcnt/maps`, and creates SAS metadata datasets in one of two layouts.

- `layout=meta` : the package metadata layout used by `%definexml()`
  (`HEADER`, `DATASETS`, `VARIABLES`, `VALUELEVEL`, `METHODS`, `CODES`,
  `COMMENTS`, `DOCUMENTS`, `WHERE_CLAUSES`, `ANALYSIS_RESULTS`)
- `layout=p21` : a Pinnacle 21 specification workbook style layout
  (`STUDY`, `DATASETS`, `VARIABLES`, `VALUELEVEL`, `WHERECLAUSES`,
  `CODELISTS`, `DICTIONARIES`, `METHODS`, `COMMENTS`, `DOCUMENTS`,
  plus `STANDARDS`, `ANALYSISDISPLAYS`, `ANALYSISRESULTS`,
  `ANALYSISDATASETS` for Define-XML 2.1)

Both Define-XML 2.0 and 2.1 are supported.

#### Parameters

- `infile` : full path of the Define-XML file (required)
- `outlib` : library for the output datasets (default `work`)
- `layout` : `meta` or `p21` (default `meta`). Both layouts reuse the same
  dataset names (e.g. `DATASETS`), so run the macro twice with different
  `outlib` when both layouts are needed.
- `version` : `auto`, `2.0` or `2.1` (default `auto`). With `auto` the
  version is detected from the `def` namespace URI in the file.
- `mapdir` : folder containing `define2.map`, the shared source XMLMap.
  The version-specific map is generated in a temporary fileref by
  substituting the `def` namespace URI and the `SXLEMAP` name; a
  `define2_0.map`/`define2_1.map` file placed in `mapdir` is used
  directly when present. Default is
  `%sysfunc(pathname(work))/sas_definer_AdditionalContent/maps`, the
  location where `%loadPackageAddCnt(sas_definer)` extracts the
  additional content of the package.


#### Example

~~~sas
%loadPackageAddCnt(sas_definer);

%define2meta(infile=C:\path\to\define.xml, outlib=work, layout=meta);
%define2meta(infile=C:\path\to\define.xml, outlib=p21spec, layout=p21);
~~~

*//*** HELP END ***/

%macro define2meta(
    infile  =
  , outlib  = work
  , layout  = meta
  , version = auto
  , mapdir  =
);

%local l_version l_stylesheet l_mapdir l_mapfile l_maparg
       l_map_own l_src_own l_staged l_stage_tables l_table l_i l_dsid;
%let l_version = ;
%let l_stylesheet = ;
%let l_map_own = 0;
%let l_src_own = 0;
%let l_staged = 0;

/* required and value checks */
%if %length(%superq(infile)) = 0 %then %do;
  %put ERROR: [&sysmacroname.] Required parameter INFILE must not be empty.;
  %return;
%end;
%if %sysfunc(fileexist(%superq(infile))) = 0 %then %do;
  %put ERROR: [&sysmacroname.] INFILE=%superq(infile) does not exist.;
  %return;
%end;
%if %sysfunc(libref(&outlib.)) ne 0 %then %do;
  %put ERROR: [&sysmacroname.] OUTLIB=&outlib. is not an assigned library.;
  %return;
%end;
%if %upcase(&layout.) ne META and %upcase(&layout.) ne P21 %then %do;
  %put ERROR: [&sysmacroname.] LAYOUT=&layout. must be META or P21.;
  %return;
%end;
%if %upcase(&version.) ne AUTO and %upcase(&version.) ne 2.0
    and %upcase(&version.) ne 2.1 %then %do;
  %put ERROR: [&sysmacroname.] VERSION=&version. must be AUTO, 2.0 or 2.1.;
  %return;
%end;

/* scan the file header: Define-XML version and stylesheet href */
data _null_;
  infile "&infile." truncover obs=50 end=_eof;
  length _v $3 _s $2000 _rxv _rxs 8;
  retain _v _s " " _rxv _rxs;
  if _n_ = 1 then do;
    _rxv = prxparse("/def\/v(2\.[01])/i");
    _rxs = prxparse('/<\?xml-stylesheet[^>]*?href\s*=\s*["'']([^"'']*)["'']/i');
  end;
  input;
  if _v = " " and prxmatch(_rxv, _infile_)
    then _v = prxposn(_rxv, 1, _infile_);
  if _s = " " and prxmatch(_rxs, _infile_)
    then _s = strip(prxposn(_rxs, 1, _infile_));
  if cmiss(_v, _s) = 0 or _eof then do;
    call symputx("l_version", _v, "L");
    call symputx("l_stylesheet", _s, "L");
    call prxfree(_rxv);
    call prxfree(_rxs);
    stop;
  end;
run;

/* resolve version */
%if %upcase(&version.) ne AUTO %then %let l_version = &version.;
%if %length(&l_version.) = 0 %then %do;
  %put ERROR: [&sysmacroname.] Could not find a Define-XML namespace (def/v2.0 or def/v2.1) in INFILE.;
  %return;
%end;

/* resolve the map file */
%if %length(%superq(mapdir)) = 0
  %then %let l_mapdir = %sysfunc(pathname(work))/sas_definer_AdditionalContent/maps;
%else %let l_mapdir = %superq(mapdir);

/* a version-specific map, when present, takes precedence over the
   generated one */
%let l_mapfile = &l_mapdir./define2_%substr(&l_version., 3, 1).map;
%let l_maparg = "&l_mapfile.";
%if %sysfunc(fileexist(&l_mapfile.)) = 0 %then %do;
  /* generate the version-specific map from the shared define2.map by
     substituting the def namespace URI and the SXLEMAP name */
  %if %sysfunc(fileexist(&l_mapdir./define2.map)) = 0 %then %do;
    %put ERROR: [&sysmacroname.] XMLMap file &l_mapdir./define2.map does not exist.;
    %put ERROR: [&sysmacroname.] Run %nrstr(%loadPackageAddCnt(sas_definer)) first, or specify MAPDIR=.;
    %goto cleanup;
  %end;
  %if %sysfunc(fileref(_d2mmap)) <= 0 %then %do;
    %put ERROR: [&sysmacroname.] FILEREF _d2mmap is already assigned.;
    %goto cleanup;
  %end;
  filename _d2mmap temp;
  %if %sysfunc(fileref(_d2mmap)) > 0 %then %do;
    %put ERROR: [&sysmacroname.] Could not assign the temporary XMLMap fileref.;
    %goto cleanup;
  %end;
  %let l_map_own = 1;
  /* both substitutions are same width, so writing each record back at
     its read length keeps indents and blank lines intact */
  data _null_;
    infile "&l_mapdir./define2.map" lrecl=32767 truncover
           encoding='UTF-8' length=_line_length;
    file _d2mmap lrecl=32767 encoding='UTF-8';
    length _line $32767;
    input;
    _line = tranwrd(_infile_, "def/v2.1", "def/v&l_version.");
    _line = tranwrd(_line, "DEFINE21", "DEFINE2%substr(&l_version., 3, 1)");
    if _line_length > 0 then put _line $varying32767. _line_length;
    else put;
  run;

  %if &syserr. > 4 or %sysfunc(fileref(_d2mmap)) ne 0 %then %do;
    %put ERROR: [&sysmacroname.] Could not generate the version-specific XMLMap. Check the SAS log.;
    %goto cleanup;
  %end;
  %let l_maparg = _d2mmap;
%end;

/* read the XML through the map */
%if %sysfunc(libref(_d2msrc)) = 0 %then %do;
  %put ERROR: [&sysmacroname.] LIBREF _d2msrc is already assigned.;
  %goto cleanup;
%end;
libname _d2msrc xmlv2 "&infile." xmlmap=&l_maparg.;

%if %sysfunc(libref(_d2msrc)) ne 0 %then %do;
  %put ERROR: [&sysmacroname.] Could not assign the XMLV2 library. Check the SAS log.;
  %goto cleanup;
%end;
%let l_src_own = 1;
/* EXIST results are undefined on sequential libraries; OPEN mode IS is
   explicitly supported for them */
%let l_dsid = %sysfunc(open(_d2msrc.MetaDataVersion, IS));
%if &l_dsid. = 0 %then %do;
  %put ERROR: [&sysmacroname.] Table MetaDataVersion not found. Check that INFILE is a Define-XML file.;
  %goto cleanup;
%end;
%if %sysfunc(close(&l_dsid.)) ne 0 %then %do;
  %put ERROR: [&sysmacroname.] Could not close _d2msrc.MetaDataVersion. Check the SAS log.;
  %goto cleanup;
%end;

/* the XMLV2 engine only provides sequential access, which limits SQL
   joins, ORDER BY and DISTINCT, so the tables read through SQL are
   staged into WORK first. DATA step merges keep reading the XML
   library directly. */
%let l_stage_tables = itemgroupitemrefs itemdefs valuelistitemrefs
                      documents annotatedcrfs;
%if %upcase(&layout.) = P21
  %then %let l_stage_tables = &l_stage_tables. supplementaldocs;

%do l_i = 1 %to %sysfunc(countw(&l_stage_tables.));
  %let l_table = %scan(&l_stage_tables., &l_i.);
  %if %sysfunc(exist(work._d2m_raw_&l_table.))
      or %sysfunc(exist(work._d2m_raw_&l_table., VIEW)) %then %do;
    %put ERROR: [&sysmacroname.] work._d2m_raw_&l_table. already exists.;
    %goto cleanup;
  %end;
%end;
%let l_staged = 1;
%do l_i = 1 %to %sysfunc(countw(&l_stage_tables.));
  %let l_table = %scan(&l_stage_tables., &l_i.);
  data work._d2m_raw_&l_table.;
    set _d2msrc.&l_table.;
  run;

  %if &syserr. > 4 %then %do;
    %put ERROR: [&sysmacroname.] Could not stage _d2msrc.&l_table. into WORK. Check the SAS log.;
    %goto cleanup;
  %end;
%end;

/* convert to the requested layout */
%if %upcase(&layout.) = META %then %do;
  %_define2meta_meta(srclib=_d2msrc, outlib=&outlib., version=&l_version.,
                     stylesheet=%superq(l_stylesheet));
%end;
%else %if %upcase(&layout.) = P21 %then %do;
  %_define2meta_p21(srclib=_d2msrc, outlib=&outlib., version=&l_version.,
                    stylesheet=%superq(l_stylesheet));
%end;

%cleanup:

/* release only what this call acquired, in reverse order */
%if &l_staged. %then %do;
  proc datasets lib=work nolist nowarn memtype=data;
    %do l_i = 1 %to %sysfunc(countw(&l_stage_tables.));
      delete _d2m_raw_%scan(&l_stage_tables., &l_i.);
    %end;
  quit;
%end;
%if &l_src_own. %then %do;
  libname _d2msrc clear;
%end;
%if &l_map_own. %then %do;
  filename _d2mmap clear;
%end;

%mend define2meta;
