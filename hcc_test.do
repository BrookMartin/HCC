*==============================================================================
* hcc_test.do  --  tests for hcc.ado using synthetic data (no real patient data)
*
* Run from the repository folder:   do hcc_test.do
* (or after -net install hcc-, from any folder). Ends with an error if any
* test fails, so it can be used for automated checking.
*==============================================================================
version 15
clear all
set more off
set varabbrev on      // Stata's default; hcc must not rely on users turning it off

* use the local copy of hcc.ado + lookup files if run from the repo root
capture confirm file "hcc.ado"
if !_rc adopath ++ "`c(pwd)'"
which hcc
findfile hcc_v28_map.csv

global HCC_FAILS = 0
global HCC_TESTS = 0
capture program drop _chk
program define _chk
    args desc cond
    global HCC_TESTS = $HCC_TESTS + 1
    capture assert `cond'
    if _rc {
        di as err "  FAIL: `desc'   [assert `cond']"
        global HCC_FAILS = $HCC_FAILS + 1
    }
    else di as txt "  pass: `desc'"
end

*------------------------------------------------------------------------------
* Synthetic wide data: up to 5 dx per row; id 7 has two rows; id 9 has no codes.
* Mix of dotted, undotted and lower-case codes.
*------------------------------------------------------------------------------
clear
input int id str10(dx1 dx2 dx3 dx4 dx5)
1 "C78.7"    "c50.911"  ""         ""      ""
2 "K7030"    "K7210"    "R4020"    ""      ""
3 "G800"     "G8190"    ""         ""      ""
4 "E1152"    ""         ""         ""      ""
5 "I509"     "E11.9"    "N18.4"    "J449"  "F32.1"
6 "Z0000"    ""         ""         ""      ""
7 "S06.1X3A" ""         ""         ""      ""
7 "R40.20"   ""         ""         ""      ""
8 "T79.4XXA" "S14.111A" "F01.C0"   ""      ""
9 ""         ""         ""         ""      ""
end
tempfile wide
save `wide'

*------------------------------------------------------------------------------
di as res _n "TEST 1: defaults (V28 map, hierarchies on)"
*------------------------------------------------------------------------------
hcc dx1-dx5, id(id)
local nids = r(N_ids)
local hv "`r(hccvars)'"
_chk "one row per id (9 ids, incl. id with no codes)"  "_N == 9"
_chk "r(N_ids) = 9"                                     "`nids' == 9"
_chk "default count/group variables exist"              "!missing(hcc_count) & !missing(hcc_grp)"
_chk "metastatic (17) supersedes breast (23)"           "HCC17 == 1 & HCC23 == 0 if id == 1"
_chk "ESLD (63) supersedes cirrhosis (64) and coma (202)" "HCC63 == 1 & HCC64 == 0 & HCC202 == 0 if id == 2"
_chk "quadriplegic CP (191) supersedes hemiplegia (253)"  "HCC191 == 1 & HCC253 == 0 if id == 3"
_chk "E11.52 maps to two HCCs (37 and 263)"             "HCC37 == 1 & HCC263 == 1 & hcc_count == 2 if id == 4"
_chk "5 HCCs -> count 5, group 4 (4+)"                  "hcc_count == 5 & hcc_grp == 4 if id == 5"
_chk "dotted/undotted codes both map (I509, E11.9)"     "HCC226 == 1 & HCC38 == 1 if id == 5"
_chk "non-HCC code -> count 0"                          "hcc_count == 0 & hcc_grp == 0 if id == 6"
_chk "codes pooled across rows; 397 supersedes 202"     "HCC397 == 1 & HCC202 == 0 & hcc_count == 1 if id == 7"
_chk "7-char / letter-suffix codes map (2, 180, 125)"   "HCC2 == 1 & HCC180 == 1 & HCC125 == 1 & hcc_count == 3 if id == 8"
_chk "id with no codes kept with zeros"                 "hcc_count == 0 if id == 9"
_chk "115 V28 flag variables created"                   "`: word count `hv'' == 115"
_chk "count equals sum of flags"                        "hcc_count == `: subinstr local hv " " " + ", all'"
capture confirm variable HCC17
_chk "flag variables use default prefix HCC"            "_rc == 0"

*------------------------------------------------------------------------------
di as res _n "TEST 2: nohier"
*------------------------------------------------------------------------------
use `wide', clear
hcc dx1-dx5, id(id) nohier
_chk "17 and 23 both kept"                              "HCC17 == 1 & HCC23 == 1 & hcc_count == 2 if id == 1"
_chk "63, 64, 202 all kept"                             "hcc_count == 3 if id == 2"
_chk "202 and 397 both kept"                            "HCC202 == 1 & HCC397 == 1 if id == 7"

*------------------------------------------------------------------------------
di as res _n "TEST 3: custom names, string id, if-condition"
*------------------------------------------------------------------------------
use `wide', clear
tostring id, gen(pid)
hcc dx1-dx5 if id != 5, id(pid) prefix(cc_) count(n_hcc) grouped(n_hcc_grp)
_chk "obs excluded by if are dropped (8 ids)"           "_N == 8"
_chk "custom prefix"                                    `"cc_17 == 1 if pid == "1""'
_chk "custom count / group names"                       `"n_hcc == 2 & n_hcc_grp == 2 if pid == "4""'

*------------------------------------------------------------------------------
di as res _n "TEST 4: long (EHR-style) data, multiple id variables"
*------------------------------------------------------------------------------
clear
input long mrn int episode str12 icd10
101 1 "I50.9"
101 1 "E11.9"
101 2 "C78.7"
102 1 "z00.00"
end
hcc icd10, id(mrn episode)
_chk "one row per mrn x episode"                        "_N == 3"
_chk "episode-specific HCCs"                            "hcc_count == 2 if mrn == 101 & episode == 1"
_chk "episode 2 only metastatic"                        "HCC17 == 1 & hcc_count == 1 if mrn == 101 & episode == 2"

*------------------------------------------------------------------------------
di as res _n "TEST 5: user-supplied mapping file (CMS-style column names, 'HCC##' values)"
*------------------------------------------------------------------------------
tempfile mymap
clear
input str10 diagnosis_code str8 v28_hcc str20 description
"I50.9"  "HCC226" "heart failure"
"E11.9"  "HCC38"  "diabetes"
"Z00.00" ""       "no HCC"
end
export delimited using "`mymap'.csv", replace
use `wide', clear
hcc dx1-dx5, id(id) mapfile("`mymap'.csv") mapvars(diagnosis_code v28_hcc) nohier nolabel
local hv "`r(hccvars)'"
_chk "only HCCs in the custom map are created"          "`: word count `hv'' == 2"
_chk "custom map applied"                               "HCC226 == 1 & HCC38 == 1 & hcc_count == 2 if id == 5"
_chk "codes not in custom map not flagged"              "hcc_count == 0 if id == 1"
capture erase "`mymap'.csv"

*------------------------------------------------------------------------------
di as res _n "TEST 6: error handling"
*------------------------------------------------------------------------------
use `wide', clear
capture noisily hcc dx1-dx5, id(id) mapfile("no_such_file.csv")
_chk "missing map file -> error"                        "_rc != 0"
capture noisily hcc dx1-dx5 if id > 100, id(id)
_chk "no observations -> error 2000"                    "_rc == 2000"
_chk "data unchanged after an error"                    "_N == 10"

*------------------------------------------------------------------------------
di _n as txt "{hline 60}"
if $HCC_FAILS == 0 {
    di as res "hcc tests: all $HCC_TESTS passed"
}
else {
    di as err "hcc tests: $HCC_FAILS of $HCC_TESTS FAILED"
    exit 9
}
