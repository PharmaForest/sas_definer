/*##ExcludeFromDocumentation##*/
/*** HELP START ***//*

### Macro `%_define2meta_p21()` (internal)

Converts the raw XMLMap tables of an XMLV2 library into a Pinnacle 21
specification workbook style layout: `STUDY`, `STANDARDS`, `DATASETS`,
`VARIABLES`, `VALUELEVEL`, `WHERECLAUSES`, `CODELISTS`, `DICTIONARIES`,
`METHODS`, `COMMENTS`, `DOCUMENTS`, plus the ARM tables
`ANALYSISDISPLAYS`, `ANALYSISRESULTS`, `ANALYSISDATASETS`.

Define-XML 2.1 only content (`STANDARDS`, `ANALYSIS*`, and columns such as
`SubClass`/`StandardOID`/`IsNonStandard`/`HasNoData`/`Source`) is produced
empty/missing for Define-XML 2.0 input.

Called by `%define2meta()`; normally not called directly.

The P21 "ID" columns are named after the entity OID (`CodeListOID`,
`WhereClauseOID`, `MethodOID`, `CommentOID`, `leafID`, ...) so that the
datasets can be merged directly by those names.

#### Parameters

- `srclib` : libref of the XMLV2 library created by `%define2meta()` (required)
- `outlib` : library for the output datasets (default `work`)
- `version` : `2.0` or `2.1` (informational only; the raw table schemas are
  identical between the two XMLMaps)
- `stylesheet` : stylesheet href detected from the `xml-stylesheet`
  processing instruction (may be empty)

*//*** HELP END ***/

%macro _define2meta_p21(
    srclib      =
  , outlib      = work
  , version     =
  , stylesheet  =
);

%local l_src l_out l_work_tables l_table l_i;
%let l_src = &srclib.;
%let l_out = &outlib.;
%let l_work_tables = _d2m_igv _d2m_itemmap _d2m_std _d2m_keyn _d2m_kv
                     _d2m_v _d2m_vlx _d2m_vl _d2m_rcw _d2m_cvv _d2m_rc2
                     _d2m_items _d2m_ar2 _d2m_avv _d2m_adv;

/* XMLV2 outputs tables in document order, so the *Seq ordinal columns of
   the raw tables are already sorted. DATA step MERGE is used directly for
   *Seq keys (the merge partner is either a raw table or a query result
   ORDER BY the same *Seq key); joins on OID strings are done with PROC
   SQL. Tables that exist only in Define-XML 2.1 (Standards, arm:*) are
   empty for 2.0, so the same code path produces empty output. */

/* refuse to overwrite pre-existing WORK members that share the
   intermediate names */
%do l_i = 1 %to %sysfunc(countw(&l_work_tables.));
  %let l_table = %scan(&l_work_tables., &l_i.);
  %if %sysfunc(exist(work.&l_table.))
      or %sysfunc(exist(work.&l_table., VIEW)) %then %do;
    %put ERROR: [&sysmacroname.] work.&l_table. already exists.;
    %return;
  %end;
%end;

/* ItemOID -> (ItemGroupOID, dataset name, variable name) */
proc sql noprint;
  create table work._d2m_igv as
    select r.itemgroupseq, r.itemoid, d.name as variable
      from work._d2m_raw_itemgroupitemrefs r
      left join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      order by r.itemgroupseq;
quit;

data work._d2m_itemmap;
  merge work._d2m_igv(in=_a)
        &l_src..itemgroupdefs(keep=itemgroupseq itemgroupoid name
                              rename=(name=dataset));
  by itemgroupseq;
  if _a;
  keep itemoid itemgroupoid dataset variable;
run;

/* ---------------------------------------------------------------------
   STUDY : Attribute / Value rows
   --------------------------------------------------------------------- */

data work._d2m_std;
  set &l_src..standards(where=(upcase(type) = "IG") obs=1);
run;

data &l_out..study(keep=attribute value);
  length attribute $64 value $2000 _stdname $128 _stdver $32 _len 8;
  merge &l_src..definedocument
        &l_src..study
        &l_src..metadataversion
        work._d2m_std(rename=(name=_stdname version=_stdver));
  /* 2.0 stores the standard as def:StandardName/Version attributes on
     MetaDataVersion; 2.1 resolves it through def:Standard[@Type="IG"]. */
  if not missing(standardname) then do;
    _stdname = standardname;
    _stdver  = standardversion;
  end;
  attribute = "StudyOID";                  value = studyoid;            output;
  attribute = "StudyName";                 value = studyname;           output;
  attribute = "StudyDescription";          value = studydescription;    output;
  attribute = "ProtocolName";              value = protocolname;        output;
  attribute = "StandardName";              value = _stdname;
  _len = lengthn(strip(_stdname));
  if _len > 2 and index(_stdname, "-") = 0
     and upcase(substrn(strip(_stdname), _len - 1, 2)) = "IG"
  then value = cats(substrn(strip(_stdname), 1, _len - 2), "-IG");
  output;
  attribute = "StandardVersion";           value = _stdver;             output;
  attribute = "DefineVersion";             value = defineversion;       output;
  attribute = "MetaDataVersionOID";        value = metadataversionoid;  output;
  attribute = "MetaDataVersionName";       value = name;                output;
  attribute = "MetaDataVersionDescription";value = description;         output;
  attribute = "FileOID";                   value = fileoid;             output;
  attribute = "FileType";                  value = filetype;            output;
  attribute = "CreationDateTime";          value = creationdatetime;    output;
  attribute = "AsOfDateTime";              value = asofdatetime;        output;
  attribute = "ODMVersion";                value = odmversion;          output;
  attribute = "Originator";                value = originator;          output;
  attribute = "SourceSystem";              value = sourcesystem;        output;
  attribute = "SourceSystemVersion";       value = sourcesystemversion; output;
  attribute = "Context";                   value = context;             output;
  attribute = "SchemaLocation";            value = schemalocation;      output;
  attribute = "Stylesheet";                value = "%superq(stylesheet)"; output;
run;

/* ---------------------------------------------------------------------
   STANDARDS : def:Standard (Define-XML 2.1; empty for 2.0)
   --------------------------------------------------------------------- */

data &l_out..standards;
  set &l_src..standards;
  keep standardoid name type publishingset version status commentoid;
run;

/* ---------------------------------------------------------------------
   DATASETS : ItemGroupDef (+ KeyVariables built from KeySequence)
   --------------------------------------------------------------------- */

proc sql noprint;
  create table work._d2m_keyn as
    select r.itemgroupseq, r.keysequence, d.name as _varname
      from work._d2m_raw_itemgroupitemrefs r
      inner join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      where r.keysequence is not missing
      order by r.itemgroupseq, r.keysequence;
quit;

data work._d2m_kv;
  length keyvariables $2000;
  retain keyvariables " ";
  set work._d2m_keyn;
  by itemgroupseq;
  if first.itemgroupseq then keyvariables = _varname;
  else keyvariables = catx(" ", keyvariables, _varname);
  if last.itemgroupseq then output;
  keep itemgroupseq keyvariables;
run;

data &l_out..datasets;
  merge &l_src..itemgroupdefs(in=_a) work._d2m_kv;
  by itemgroupseq;
  if _a;
  order         = itemgroupseq;
  dataset       = name;
  referencedata = isreferencedata;
  keep order dataset label class subclass structure purpose keyvariables
       domain sasdatasetname repeating referencedata hasnodata
       standardoid isnonstandard archivelocationid leafid href title
       commentoid itemgroupoid;
run;

/* ---------------------------------------------------------------------
   VARIABLES : ItemRef + ItemGroupDef + ItemDef
   --------------------------------------------------------------------- */

proc sql noprint;
  create table work._d2m_v as
    select r.*, d.name, d.label, d.datatype, d.length,
           d.significantdigits, d.origintype, d.pagerefs,
           d.origindescription, d.displayformat, d.codelistoid,
           d.valuelistoid, d.commentoid, d.originsource, d.leafid,
           d.sasfieldname
      from work._d2m_raw_itemgroupitemrefs r
      left join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      order by r.itemgroupseq, r.ordernumber;
quit;

data &l_out..variables;
  merge work._d2m_v(in=_a)
        &l_src..itemgroupdefs(keep=itemgroupseq itemgroupoid name
                              rename=(name=dataset));
  by itemgroupseq;
  if _a;
  order          = ordernumber;
  variable       = name;
  format         = displayformat;
  origin         = origintype;
  source         = originsource;
  origindocument = leafid;
  pages          = pagerefs;
  predecessor    = origindescription;
  keep order dataset variable label datatype length significantdigits
       format mandatory codelistoid origin source origindocument pages
       predecessor methodoid role rolecodelistoid commentoid itemgroupoid
       itemoid keysequence sasfieldname valuelistoid isnonstandard
       hasnodata collectionexceptionconditionoid;
run;

/* ---------------------------------------------------------------------
   VALUELEVEL : ValueListDef ItemRef + parent variable + ItemDef

   The ValueListDef link is a *Seq merge; the parent-variable resolution
   (ItemDef@ValueListOID -> ItemOID -> item map) and the item itself are
   OID joins and stay in a single query.
   --------------------------------------------------------------------- */

data work._d2m_vlx;
  merge work._d2m_raw_valuelistitemrefs(in=_a) &l_src..valuelists;
  by valuelistseq;
  if _a;
run;

proc sql noprint;
  create table work._d2m_vl as
    select r.*, p.itemoid as parentitemoid,
           m.itemgroupoid as pdatasetoid, m.dataset as pdataset,
           m.variable as parentvariable,
           d.name, d.label, d.datatype, d.length,
           d.significantdigits, d.origintype, d.pagerefs,
           d.origindescription, d.displayformat, d.codelistoid,
           d.commentoid, d.originsource, d.leafid
      from work._d2m_vlx r
      left join work._d2m_raw_itemdefs(where=(valuelistoid ne " ")) p
        on r.valuelistoid = p.valuelistoid
      left join work._d2m_itemmap m
        on p.itemoid = m.itemoid
      left join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      order by r.valuelistseq, r.ordernumber;
quit;

data &l_out..valuelevel;
  set work._d2m_vl;
  order          = ordernumber;
  value          = name;
  dataset        = pdataset;
  variable       = parentvariable;
  itemgroupoid   = pdatasetoid;
  format         = displayformat;
  origin         = origintype;
  source         = originsource;
  origindocument = leafid;
  pages          = pagerefs;
  predecessor    = origindescription;
  keep itemgroupoid dataset variable value whereclauseoid order label
       datatype length significantdigits format mandatory codelistoid
       origin source origindocument pages predecessor methodoid role
       commentoid itemoid parentitemoid valuelistoid keysequence
       collectionexceptionconditionoid;
run;

/* ---------------------------------------------------------------------
   WHERECLAUSES : WhereClauseDef + RangeCheck + CheckValue
   --------------------------------------------------------------------- */

data work._d2m_rcw;
  merge &l_src..whereclauserangechecks(in=_a) &l_src..whereclausedefs;
  by whereclauseseq;
  if _a;
  if first.whereclauseseq then seq = 0;
  seq + 1;
  keep whereclauseseq rangecheckseq whereclauseoid seq softhard itemoid
       comparator commentoid;
run;

data work._d2m_cvv;
  length value $2000;
  retain value " ";
  set &l_src..whereclausecheckvalues;
  by rangecheckseq;
  if first.rangecheckseq then value = checkvalue;
  else value = catx(",", value, checkvalue);
  if last.rangecheckseq then output;
  keep rangecheckseq value;
run;

data work._d2m_rc2;
  merge work._d2m_rcw(in=_a) work._d2m_cvv;
  by rangecheckseq;
  if _a;
run;

/* resolve the tested ItemOID to dataset / variable names */
proc sql noprint;
  create table &l_out..whereclauses as
    select rc.whereclauseoid, rc.seq, m.dataset, m.variable, rc.itemoid,
           rc.comparator, rc.softhard, rc.value, rc.commentoid
      from work._d2m_rc2 rc
      left join work._d2m_itemmap m
        on rc.itemoid = m.itemoid
      order by rc.whereclauseseq, rc.seq;
quit;

/* ---------------------------------------------------------------------
   CODELISTS : CodeList + (CodeListItem | EnumeratedItem)

   A CodeList has either CodeListItems or EnumeratedItems, so
   interleaving by CodeListSeq produces a clean union already ordered.
   --------------------------------------------------------------------- */

data work._d2m_items;
  set &l_src..codelistitems &l_src..enumerateditems;
  by codelistseq;
run;

data &l_out..codelists;
  merge work._d2m_items(in=_x)
        &l_src..codelists(keep=codelistseq codelistoid name datatype
                          sasformatname commentoid aliasname standardoid
                          isnonstandard rename=(aliasname=_clalias));
  by codelistseq;
  if _x;
  order           = ordernumber;
  term            = codedvalue;
  decodedvalue    = decode;
  ncitermcode     = aliasname;
  ncicodelistcode = _clalias;
  keep codelistoid name datatype sasformatname order term decodedvalue
       ncitermcode ncicodelistcode rank extendedvalue commentoid
       standardoid isnonstandard;
run;

/* ---------------------------------------------------------------------
   DICTIONARIES : CodeList with ExternalCodeList
   --------------------------------------------------------------------- */

data &l_out..dictionaries;
  set &l_src..codelists(where=(dictionary ne " "));
  version = dictionaryversion;
  href    = dictionaryhref;
  ref     = dictionaryref;
  keep codelistoid name datatype dictionary version href ref;
run;

/* ---------------------------------------------------------------------
   METHODS : MethodDef
   --------------------------------------------------------------------- */

data &l_out..methods;
  set &l_src..methoddefs;
  keep methodoid name type description leafid pagerefs pagereftype
       pagereftitle firstpage lastpage;
run;

/* ---------------------------------------------------------------------
   COMMENTS : CommentDef
   --------------------------------------------------------------------- */

data &l_out..comments;
  set &l_src..commentdefs;
  keep commentoid description leafid pagerefs pagereftype pagereftitle
       firstpage lastpage;
run;

/* ---------------------------------------------------------------------
   DOCUMENTS : def:leaf (+ AnnotatedCRF / SupplementalDoc flags)
   --------------------------------------------------------------------- */

proc sql noprint;
  create table &l_out..documents as
    select d.*,
           case when a.leafid ne " " then 1 else 0 end as annotatedcrf,
           case when s.leafid ne " " then 1 else 0 end as supplementaldoc
      from work._d2m_raw_documents d
      left join (select distinct leafid from work._d2m_raw_annotatedcrfs) a
        on d.leafid = a.leafid
      left join (select distinct leafid from work._d2m_raw_supplementaldocs) s
        on d.leafid = s.leafid;
quit;

/* ---------------------------------------------------------------------
   ARM : AnalysisResultDisplays (Define-XML 2.1; empty for 2.0)
   --------------------------------------------------------------------- */

data &l_out..analysisdisplays;
  set &l_src..resultdisplays;
  keep resultdisplayoid name description leafid pagerefs pagereftype
       pagereftitle;
run;

data work._d2m_ar2;
  merge &l_src..analysisresults(in=_a)
        &l_src..resultdisplays(keep=resultdisplayseq resultdisplayoid name
                               rename=(name=_displayname));
  by resultdisplayseq;
  if _a;
run;

data &l_out..analysisresults;
  length docleafid $200 docpagerefs $2000 docpagereftype $200
         docpagereftitle $2000 joincommentoid $200 context $200;
  merge work._d2m_ar2(in=_a)
        &l_src..analysisdocumentation
        &l_src..analysisprogrammingcode;
  by analysisresultseq;
  if _a;
  displayname    = _displayname;
  joincommentoid = analysisdatasetscommentoid;
  docleafid      = leafid;
  docpagerefs    = pagerefs;
  docpagereftype = pagereftype;
  docpagereftitle= pagereftitle;
  keep resultdisplayoid displayname analysisresultoid parameteroid
       analysisreason analysispurpose description documentation
       docleafid docpagerefs docpagereftype docpagereftitle
       joincommentoid context code;
run;

/* analysis variables concatenated per analysis dataset */
data work._d2m_avv;
  length analysisvariables $2000;
  retain analysisvariables " ";
  set &l_src..analysisvariables;
  by analysisdatasetseq;
  if first.analysisdatasetseq then analysisvariables = itemoid;
  else analysisvariables = catx(",", analysisvariables, itemoid);
  if last.analysisdatasetseq then output;
  keep analysisdatasetseq analysisvariables;
run;

data work._d2m_adv;
  merge &l_src..analysisdatasets(in=_a) work._d2m_avv;
  by analysisdatasetseq;
  if _a;
run;

data &l_out..analysisdatasets;
  merge work._d2m_adv(in=_a)
        work._d2m_ar2(keep=analysisresultseq analysisresultoid
                      resultdisplayoid);
  by analysisresultseq;
  if _a;
  keep resultdisplayoid analysisresultoid analysisdatasetseq itemgroupoid
       whereclauseoid commentoid analysisvariables;
run;

/* clean up intermediate datasets */
proc datasets lib=work nolist nowarn memtype=data;
  delete &l_work_tables.;
quit;

%mend _define2meta_p21;
