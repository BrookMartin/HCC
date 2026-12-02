{smcl}
{* *! version 1.0.1  01dec2026}{...}
{title:Title}

{phang}
{bf:hcc} {hline 2} CMS Hierarchical Condition Categories (V28 by default) from ICD-10-CM codes


{title:Syntax}

{p 8 16 2}
{cmd:hcc} {it:dxvars} {ifin}{cmd:,} {opt id(varlist)} [{it:options}]

{synoptset 24 tabbed}{...}
{synopthdr}
{synoptline}
{synopt:{opt id(varlist)}}required; the unit of analysis (patient, patient-index episode, discharge...){p_end}
{synopt:{opt map:file(file)}}code-to-HCC map (.csv or .dta); default {cmd:hcc_v28_map.csv}{p_end}
{synopt:{opt mapv:ars(code hcc)}}names of the code and HCC columns in {cmd:mapfile()}; default = first two columns{p_end}
{synopt:{opt hier:file(file)}}hierarchy file; default {cmd:hcc_v28_hier.csv}{p_end}
{synopt:{opt lab:file(file)}}label file; default {cmd:hcc_v28_labels.csv}{p_end}
{synopt:{opt pre:fix(name)}}prefix of the flag variables; default {cmd:HCC} (HCC17, HCC18, ...){p_end}
{synopt:{opt count(name)}}name of the count variable; default {cmd:hcc_count}{p_end}
{synopt:{opt group:ed(name)}}name of the grouped count (0,1,2,3,4+); default {cmd:hcc_grp}{p_end}
{synopt:{opt nohier}}do not apply hierarchies{p_end}
{synopt:{opt nolabel}}do not attach HCC labels{p_end}
{synoptline}


{title:Description}

{pstd}
{cmd:hcc} flags every HCC in the mapping file, applies the CMS hierarchies (for each
HCC present, the HCCs it supersedes are set to 0, processed in ascending HCC order
as in the CMS software), and creates the number of HCCs and a grouped count.
{it:dxvars} are one or more string diagnosis variables. Data may be wide (several
dx columns per row) and/or long (several rows per id). Dots, blanks and case are
ignored, so EHR-style codes ("I50.9") and claims-style codes ("I509") both work.

{pstd}
{bf:The data in memory are replaced by one observation per id.} Ids whose dx codes
match no HCC are kept with all flags = 0. Restrict the data to the desired lookback
window {it:before} calling {cmd:hcc}, then merge the result back on {it:id}.

{pstd}
Map codes are treated as {bf:prefixes}: a map row "B20" matches B20 and every code
beginning with B20. A full CMS mapping (one row per complete code) therefore gives
exact matching. A code may map to more than one HCC.


{title:Lookup files}

{pstd}
Put {cmd:hcc.ado}, {cmd:hcc.sthlp} and the three .csv files in the same folder on
the adopath (e.g., your PERSONAL folder: type {cmd:sysdir}).

{p2colset 8 30 32 2}{...}
{p2col:{cmd:hcc_v28_map.csv}}{cmd:code,hcc}: ICD-10-CM code or prefix (no dots), HCC number{p_end}
{p2col:{cmd:hcc_v28_hier.csv}}{cmd:hcc,drops}: e.g. {cmd:17,"18 19 20 21 22 23"}{p_end}
{p2col:{cmd:hcc_v28_labels.csv}}{cmd:hcc,label}{p_end}

{pstd}
To use the official CMS mapping instead (recommended for publication), export
the CMS "ICD-10 Mappings" file to .csv and point {cmd:hcc} at it; HCC values like
"HCC17" or "17" are both accepted, and codes with no V28 HCC are ignored:

{phang2}{cmd:. hcc dx1-dx25, id(key) mapfile("2026 Midyear_Final ICD-10-CM Mappings.csv") mapvars(diagnosiscode cmshccmodelcategoryv28)}{p_end}

{pstd}
The same mechanism works for other versions (V24) or other classification
systems: supply a map, hierarchy and label file in the same format.
CMS age/sex edits to the mapping are {bf:not} applied.


{title:Examples}

{pstd}Medicare claims (Part B / inpatient / outpatient appended), 180-day lookback:{p_end}
{phang2}{cmd:. joinby bene_id using cohort_index    // bene_id, rowid, indexdt}{p_end}
{phang2}{cmd:. keep if inrange(clm_from_dt, indexdt-180, indexdt-1)}{p_end}
{phang2}{cmd:. hcc icd_dgns_cd*, id(rowid)}{p_end}
{phang2}{cmd:. merge 1:1 rowid using cohort_index}{p_end}

{pstd}HCUP State Inpatient Database (one row per discharge, wide dx):{p_end}
{phang2}{cmd:. hcc I10_DX1-I10_DX30, id(KEY) prefix(hcc_) count(n_hcc) grouped(n_hcc_grp)}{p_end}

{pstd}EHR problem list (long: one row per patient-diagnosis):{p_end}
{phang2}{cmd:. hcc icd10_code if dx_date < surgery_date, id(mrn)}{p_end}


{title:Stored results}

{p2colset 8 24 26 2}{...}
{p2col:{cmd:r(N_ids)}}number of ids{p_end}
{p2col:{cmd:r(N_codes)}}distinct dx codes{p_end}
{p2col:{cmd:r(N_mapped)}}distinct dx codes mapped to >= 1 HCC{p_end}
{p2col:{cmd:r(N_with_hcc)}}ids with >= 1 HCC{p_end}
{p2col:{cmd:r(hccvars)}}names of the flag variables{p_end}


{title:Author}

{pstd}Brook Martin{p_end}
{pstd}{browse "https://github.com/BrookMartin/HCC"}{p_end}
