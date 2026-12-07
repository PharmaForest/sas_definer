/*##ExcludeFromDocumentation##*/
/*** HELP START ***//*

### Macro `%_define2meta_meta()` (internal)

Converts the raw XMLMap tables of an XMLV2 library into the package metadata
layout (`HEADER`, `DATASETS`, `VARIABLES`, `VALUELEVEL`, `METHODS`, `CODES`,
`COMMENTS`, `DOCUMENTS`, `WHERE_CLAUSES`, `ANALYSIS_RESULTS`) used by
`%definexml()`.

Called by `%define2meta()`; normally not called directly.

#### Parameters

- `srclib` : libref of the XMLV2 library created by `%define2meta()` (required)
- `outlib` : library for the output datasets (default `work`)
- `version` : `2.0` or `2.1` (informational only; the raw table schemas are
  identical between the two XMLMaps)
- `stylesheet` : stylesheet href detected from the `xml-stylesheet`
  processing instruction (may be empty)

*//*** HELP END ***/

%macro _define2meta_meta(
    srclib      =
  , outlib      = work
  , version     =
  , stylesheet  =
);

%local l_src l_out l_work_tables l_table l_i;
%let l_src = &srclib.;
%let l_out = &outlib.;
%let l_work_tables = _d2m_std _d2m_v _d2m_vl _d2m_rcw _d2m_cvv _d2m_items
                     _d2m_doc _d2m_ar2 _d2m_avv _d2m_adv;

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

/* ---------------------------------------------------------------------
   HEADER : ODM + Study + MetaDataVersion (+ def:Standard Type="IG" in 2.1)
   --------------------------------------------------------------------- */

data work._d2m_std;
  set &l_src..standards(where=(upcase(type) = "IG") obs=1);
run;

data &l_out..header;
  %definexml_attributes_for(header);
  merge &l_src..definedocument
        &l_src..study
        &l_src..metadataversion
        work._d2m_std(rename=(name=_stdname version=_stdver));
  stylesheet = "%superq(stylesheet)";
  /* 2.0 stores the standard as def:StandardName/Version attributes on
     MetaDataVersion; 2.1 resolves it through def:Standard[@Type="IG"]. */
  if missing(standardname) then do;
    standard = _stdname;
    version  = _stdver;
  end;
  else do;
    standard = standardname;
    version  = standardversion;
  end;
  /* normalize "ADaMIG" style names to "ADaM-IG" (best effort) */
  _len = lengthn(strip(standard));
  if _len > 2 and index(standard, "-") = 0
     and upcase(substrn(strip(standard), _len - 1, 2)) = "IG"
  then standard = cats(substrn(strip(standard), 1, _len - 2), "-IG");
  keep fileoid studyoid studyname studydescription protocolname
       standard version schemalocation stylesheet originator;
run;

/* ---------------------------------------------------------------------
   DATASETS : ItemGroupDef
   --------------------------------------------------------------------- */

data &l_out..datasets;
  %definexml_attributes_for(datasets);
  set &l_src..itemgroupdefs;
  domain          = name;
  description     = label;
  comment         = commentoid;
  ordid           = itemgroupseq;
  if lengthn(href) > 4 and lowcase(substrn(href, lengthn(href) - 3, 4)) = ".xpt"
    then archivelocation = substrn(href, 1, lengthn(href) - 4);
  else archivelocation = href;
  keep domain description class structure purpose archivelocation
       repeating isreferencedata comment ordid;
run;

/* ---------------------------------------------------------------------
   VARIABLES : ItemRef (in ItemGroupDef) + ItemGroupDef name + ItemDef
   --------------------------------------------------------------------- */

proc sql noprint;
  create table work._d2m_v as
    select r.*, d.name, d.label, d.datatype, d.length,
           d.significantdigits, d.origintype, d.pagerefs,
           d.origindescription, d.displayformat, d.codelistoid,
           d.valuelistoid, d.commentoid
      from work._d2m_raw_itemgroupitemrefs r
      left join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      order by r.itemgroupseq, r.ordernumber;
quit;

data &l_out..variables;
  %definexml_attributes_for(variables);
  merge work._d2m_v(in=_a)
        &l_src..itemgroupdefs(keep=itemgroupseq name
                              rename=(name=domain));
  by itemgroupseq;
  if _a;
  varnum       = ordernumber;
  variable     = name;
  type         = datatype;
  origin       = origintype;
  crfpage      = pagerefs;
  predecessor  = origindescription;
  computationmethodoid = methodoid;
  if lowcase(codelistoid) =: "cl." then codelistname = substr(codelistoid, 4);
  else codelistname = codelistoid;
  comment      = commentoid;
  keep domain varnum variable label keysequence type length significantdigits
       origin crfpage predecessor displayformat computationmethodoid
       codelistname mandatory valuelistoid comment;
run;

/* ---------------------------------------------------------------------
   VALUELEVEL : ValueListDef ItemRef + ValueListOID + ItemDef
   --------------------------------------------------------------------- */

proc sql noprint;
  create table work._d2m_vl as
    select r.*, d.name, d.label, d.datatype, d.length,
           d.significantdigits, d.origintype, d.pagerefs,
           d.origindescription, d.displayformat, d.codelistoid,
           d.commentoid
      from work._d2m_raw_valuelistitemrefs r
      left join work._d2m_raw_itemdefs d
        on r.itemoid = d.itemoid
      order by r.valuelistseq, r.ordernumber;
quit;

data &l_out..valuelevel;
  %definexml_attributes_for(valuelevel);
  merge work._d2m_vl(in=_a)
        &l_src..valuelists(keep=valuelistseq valuelistoid);
  by valuelistseq;
  if _a;
  valueorder   = ordernumber;
  valuename    = name;
  type         = datatype;
  origin       = origintype;
  if notdigit(strip(scan(pagerefs, 1, " "))) = 0
    then crfpage = input(scan(pagerefs, 1, " "), best.);
  predecessor  = origindescription;
  computationmethodoid = methodoid;
  if lowcase(codelistoid) =: "cl." then codelistname = substr(codelistoid, 4);
  else codelistname = codelistoid;
  description  = label;
  comment      = commentoid;
  keep valuelistoid valueorder valuename itemoid whereclauseoid type length
       origin crfpage predecessor computationmethodoid codelistname
       significantdigits displayformat mandatory description comment;
run;

/* ---------------------------------------------------------------------
   WHERE_CLAUSES : WhereClauseDef + RangeCheck + CheckValue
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
  length values $2000;
  retain values " ";
  set &l_src..whereclausecheckvalues;
  by rangecheckseq;
  if first.rangecheckseq then values = checkvalue;
  else values = catx(",", values, checkvalue);
  if last.rangecheckseq then output;
  keep rangecheckseq values;
run;

data &l_out..where_clauses;
  length whereclauseoid $200 seq 8 softhard $200 itemoid $200
         comparator $200 values $2000 commentoid $200;
  merge work._d2m_rcw(in=_a) work._d2m_cvv;
  by rangecheckseq;
  if _a;
run;

/* ---------------------------------------------------------------------
   CODES : CodeList + (CodeListItem | EnumeratedItem)

   A CodeList has either CodeListItems or EnumeratedItems, so
   interleaving by CodeListSeq produces a clean union already ordered.
   --------------------------------------------------------------------- */

data work._d2m_items;
  set &l_src..codelistitems(in=_a) &l_src..enumerateditems;
  by codelistseq;
  _decoded = _a;
run;

data &l_out..codes;
  %definexml_attributes_for(codes);
  length _rest $200;
  merge work._d2m_items(in=_x)
        &l_src..codelists(keep=codelistseq codelistoid name datatype
                          dictionary dictionaryversion);
  by codelistseq;
  /* external dictionaries are kept even without enum/item rows */
  if _x or not missing(dictionary);
  if lowcase(codelistoid) =: "cl." then do;
    _rest = substrn(codelistoid, 4);
    codelistname = scan(_rest, 1, ".");
    if index(_rest, ".") > 0
      then oid_postfix = substrn(_rest, index(_rest, ".") + 1);
  end;
  else codelistname = codelistoid;
  codelistlabel      = name;
  rank               = ordernumber;
  code               = aliasname;
  extendedvalue_ny   = extendedvalue;
  translated         = decode;
  type               = datatype;
  codelistdictionary = dictionary;
  codelistversion    = dictionaryversion;
  if _decoded then decoded = "YES";
  else decoded = "NO";
  keep codelistname codelistlabel rank code codedvalue extendedvalue_ny
       translated type codelistdictionary codelistversion decoded oid_postfix;
run;

/* ---------------------------------------------------------------------
   METHODS : MethodDef
   --------------------------------------------------------------------- */

data &l_out..methods;
  %definexml_attributes_for(methods);
  set &l_src..methoddefs;
  computationmethodoid  = methodoid;
  computationmethodname = name;
  computationmethodtype = type;
  pdfleaf               = leafid;
  if pagereftype = "NamedDestination" then pdfdestination = pagerefs;
  else pdfpage = pagerefs;
  keep computationmethodoid computationmethodname computationmethodtype
       description pdfleaf pdfpage pdfdestination;
run;

/* ---------------------------------------------------------------------
   COMMENTS : CommentDef
   --------------------------------------------------------------------- */

data &l_out..comments;
  %definexml_attributes_for(comments);
  set &l_src..commentdefs;
  pdfleaf = leafid;
  if pagereftype = "NamedDestination" then pdfdestination = pagerefs;
  else pdfpage = pagerefs;
  keep commentoid description pdfleaf pdfpage pdfdestination;
run;

/* ---------------------------------------------------------------------
   DOCUMENTS : def:leaf (+ AnnotatedCRF flag)
   --------------------------------------------------------------------- */

proc sql noprint;
  create table work._d2m_doc as
    select d.*,
           case when a.leafid ne " " then 1 else 0 end as annotatedcrf
      from work._d2m_raw_documents d
      left join (select distinct leafid from work._d2m_raw_annotatedcrfs) a
        on d.leafid = a.leafid;
quit;

data &l_out..documents;
  %definexml_attributes_for(documents);
  set work._d2m_doc;
  pdfleaf  = leafid;
  pdflink  = href;
  pdftitle = title;
  keep pdfleaf pdflink pdftitle annotatedcrf;
run;

/* ---------------------------------------------------------------------
   ANALYSIS_RESULTS : ARM (Define-XML 2.1; empty for 2.0)
   --------------------------------------------------------------------- */

data work._d2m_ar2;
  merge &l_src..analysisresults(in=_a)
        &l_src..resultdisplays(keep=resultdisplayseq resultdisplayoid name
                               rename=(name=_displayname));
  by resultdisplayseq;
  if _a;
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

data &l_out..analysis_results;
  length displayid $200 displayname $2000 resultname $200 paramcd $200
         reason $2000 purpose $2000 analysisdataset $200 whereclauseoid $200
         analysisvariables $2000 documentation $2000 refleafid $200
         docpages $2000 context $200 programmingcode $32767 joincomment $200;
  merge work._d2m_adv(in=_a)
        work._d2m_ar2
        &l_src..analysisdocumentation(keep=analysisresultseq documentation
                                        leafid pagerefs)
        &l_src..analysisprogrammingcode;
  by analysisresultseq;
  if _a;
  displayid         = resultdisplayoid;
  displayname       = _displayname;
  resultname        = analysisresultoid;
  paramcd           = parameteroid;
  reason            = analysisreason;
  purpose           = analysispurpose;
  analysisdataset   = itemgroupoid;
  refleafid         = leafid;
  docpages          = pagerefs;
  programmingcode   = code;
  joincomment       = analysisdatasetscommentoid;
  keep displayid displayname resultname paramcd reason purpose
       analysisdataset whereclauseoid analysisvariables documentation
       refleafid docpages context programmingcode joincomment;
run;

/* clean up intermediate datasets */
proc datasets lib=work nolist nowarn memtype=data;
  delete &l_work_tables.;
quit;

%mend _define2meta_meta;
