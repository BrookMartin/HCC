*! hcc 1.0.1  01dec2026  (1.0.1: exact variable matching; safe under varabbrev on)
*! CMS Hierarchical Condition Categories from ICD-10-CM diagnosis codes:
*! condition flags, CMS hierarchies, HCC count and grouped count (0,1,2,3,4+).
*! Author: Brook Martin   https://github.com/BrookMartin/HCC
*! Works on any long or wide diagnosis data (Medicare claims, HCUP SID, EHR).
*!
*! Default lookup files (place in the same folder as hcc.ado, or any adopath dir):
*!   hcc_v28_map.csv     code,hcc     ICD-10-CM code or code PREFIX (no dots) -> HCC
*!   hcc_v28_hier.csv    hcc,drops    "HCC h is present -> set these HCCs to 0"
*!   hcc_v28_labels.csv  hcc,label
*! The data in memory are REPLACED by one row per id (like collapse).

program define hcc, rclass
    version 15
    syntax varlist(min=1 string) [if] [in], ID(varlist) ///
        [ MAPfile(string) HIERfile(string) LABfile(string) MAPVars(string) ///
          PREfix(name) COUNT(name) GROUPed(name) noHIER noLABel ]

    * ---------------- defaults & lookup files ------------------------------
    if "`prefix'"  == "" local prefix  "HCC"
    if "`count'"   == "" local count   "hcc_count"
    if "`grouped'" == "" local grouped "hcc_grp"
    local dflt_map  "hcc_v28_map.csv"
    local dflt_hier "hcc_v28_hier.csv"
    local dflt_lab  "hcc_v28_labels.csv"
    foreach f in map hier lab {
        if "``f'file'" == "" {
            capture findfile `dflt_`f''
            if _rc {
                di as err "hcc: default lookup file `dflt_`f'' not found on the adopath;" ///
                    " put it next to hcc.ado or specify `f'file()"
                exit 601
            }
            local `f'file "`r(fn)'"
        }
        else confirm file "``f'file'"
    }
    foreach v of local id {
        if inlist("`v'", "`count'", "`grouped'") {
            di as err "hcc: id variable `v' clashes with count()/grouped() name"
            exit 198
        }
    }

    marksample touse, novarlist
    quietly count if `touse'
    if r(N) == 0 error 2000

    preserve
    tempfile base ids dxlong codes hits mapf res

    quietly keep if `touse'
    keep `id' `varlist'
    quietly save `base'
    keep `id'
    quietly duplicates drop
    quietly save `ids'
    local n_ids = _N

    * ---------------- stack diagnoses: one row per id x code ----------------
    local first 1
    foreach v of local varlist {
        quietly use `id' `v' using `base', clear
        rename `v' _hcc_dx
        quietly replace _hcc_dx = upper(subinstr(subinstr(strtrim(_hcc_dx), ".", "", .), " ", "", .))
        quietly drop if _hcc_dx == ""
        if !`first' quietly append using `dxlong'
        quietly save `dxlong', replace
        local first 0
    }
    quietly duplicates drop

    * ---------------- mapping file ------------------------------------------
    if lower(substr("`mapfile'", -4, .)) == ".dta" quietly use "`mapfile'", clear
    else quietly import delimited using "`mapfile'", clear varnames(1) stringcols(_all)
    if "`mapvars'" != "" {
        tokenize `mapvars'
        confirm variable `1' `2'
        keep `1' `2'
        rename (`1' `2') (_hcc_code _hcc_num)
    }
    else {
        quietly ds
        local v1 : word 1 of `r(varlist)'
        local v2 : word 2 of `r(varlist)'
        keep `v1' `v2'
        rename (`v1' `v2') (_hcc_code _hcc_num)
    }
    capture confirm string variable _hcc_code
    if _rc quietly tostring _hcc_code, replace
    capture confirm string variable _hcc_num
    if !_rc {
        quietly replace _hcc_num = ustrregexra(_hcc_num, "[^0-9]", "")      // "HCC17" -> 17
        quietly destring _hcc_num, replace
    }
    quietly replace _hcc_code = upper(subinstr(subinstr(strtrim(_hcc_code), ".", "", .), " ", "", .))
    quietly drop if _hcc_code == "" | missing(_hcc_num)
    quietly duplicates drop
    if _N == 0 {
        di as err "hcc: no usable rows in mapping file `mapfile'"
        exit 459
    }
    gen byte _hcc_len = strlen(_hcc_code)
    quietly levelsof _hcc_len, local(lens)
    quietly levelsof _hcc_num, local(allh)
    quietly save `mapf'

    * ---------------- prefix match: each map code matches dx starting with it
    quietly use `dxlong', clear
    keep _hcc_dx
    quietly duplicates drop
    local n_codes = _N
    quietly save `codes'
    local firsth 1
    foreach L of local lens {
        tempfile mL
        quietly use `mapf' if _hcc_len == `L', clear
        drop _hcc_len
        quietly save `mL'
        quietly use `codes', clear
        gen _hcc_code = substr(_hcc_dx, 1, `L')
        quietly joinby _hcc_code using `mL'
        if !`firsth' quietly append using `hits'
        quietly save `hits', replace
        local firsth 0
    }
    keep _hcc_dx _hcc_num
    quietly duplicates drop
    quietly save `hits', replace
    quietly egen _t = tag(_hcc_dx)
    quietly count if _t
    local n_codes_m = r(N)

    * ---------------- id x HCC -> wide flags ---------------------------------
    quietly use `dxlong', clear
    quietly joinby _hcc_dx using `hits'
    keep `id' _hcc_num
    quietly duplicates drop
    if _N == 0 {
        quietly use `ids', clear
    }
    else {
        gen byte _hcc_v = 1
        quietly reshape wide _hcc_v, i(`id') j(_hcc_num)
        quietly merge 1:1 `id' using `ids', nogen
    }
    foreach h of local allh {
        capture confirm variable _hcc_v`h', exact
        if _rc quietly gen byte _hcc_v`h' = 0
        quietly replace _hcc_v`h' = 0 if missing(_hcc_v`h')
        rename _hcc_v`h' `prefix'`h'
    }
    local hv
    foreach h of local allh {
        local hv `hv' `prefix'`h'
    }

    * ---------------- hierarchies (CMS order: ascending dominant HCC) -------
    if "`hier'" != "nohier" {
        quietly save `res'
        quietly import delimited using "`hierfile'", clear varnames(1) stringcols(_all)
        quietly ds
        local v1 : word 1 of `r(varlist)'
        local v2 : word 2 of `r(varlist)'
        quietly replace `v1' = ustrregexra(`v1', "[^0-9]", "")
        quietly destring `v1', replace
        quietly replace `v2' = subinstr(stritrim(strtrim(ustrregexra(`v2', "[^0-9 ]", " "))), " ", ",", .)
        sort `v1'
        local rules
        forvalues i = 1/`=_N' {
            local rules `rules' `=`v1'[`i']':`=`v2'[`i']'
        }
        quietly use `res', clear
        foreach r of local rules {
            gettoken h d : r, parse(":")
            local d = subinstr(subinstr("`d'", ":", "", 1), ",", " ", .)
            capture confirm variable `prefix'`h', exact
            if _rc continue
            foreach x of local d {
                capture confirm variable `prefix'`x', exact
                if !_rc quietly replace `prefix'`x' = 0 if `prefix'`h' == 1
            }
        }
    }

    * ---------------- count, grouped count, labels ---------------------------
    quietly egen int `count' = rowtotal(`hv')
    gen byte `grouped' = min(`count', 4)
    label define `grouped'_lbl 0 "0" 1 "1" 2 "2" 3 "3" 4 "4+", replace
    label values `grouped' `grouped'_lbl
    label variable `count'   "Number of HCCs (after hierarchies)"
    label variable `grouped' "HCC count group (0, 1, 2, 3, 4+)"

    if "`label'" != "nolabel" {
        quietly save `res', replace
        quietly import delimited using "`labfile'", clear varnames(1) stringcols(_all)
        quietly ds
        local v1 : word 1 of `r(varlist)'
        local v2 : word 2 of `r(varlist)'
        quietly replace `v1' = ustrregexra(`v1', "[^0-9]", "")
        local nl = _N
        forvalues i = 1/`nl' {
            local lh`i' = `v1'[`i']
            local ll`i' = substr(strtrim(`v2'[`i']), 1, 70)      // variable labels max 80 chars
        }
        quietly use `res', clear
        forvalues i = 1/`nl' {
            capture confirm variable `prefix'`lh`i'', exact
            if !_rc label variable `prefix'`lh`i'' `"HCC `lh`i'': `ll`i''"'
        }
    }

    order `id' `count' `grouped' `hv'
    quietly compress
    restore, not

    quietly count if `count' > 0
    local n_any = r(N)
    di as txt _n "hcc: " as res %12.0fc `n_ids' as txt " ids;  " ///
        as res %10.0fc `n_codes' as txt " distinct dx codes, " ///
        as res %10.0fc `n_codes_m' as txt " mapped to >=1 HCC;  " ///
        as res %5.1f 100*`n_any'/`n_ids' as txt "% of ids with >=1 HCC"
    di as txt "     map: `mapfile'"
    if "`hier'" != "nohier" di as txt "     hierarchy: `hierfile'"
    else                     di as txt "     hierarchy: NOT applied (nohier)"

    return scalar N_ids      = `n_ids'
    return scalar N_codes    = `n_codes'
    return scalar N_mapped   = `n_codes_m'
    return scalar N_with_hcc = `n_any'
    return local  hccvars      "`hv'"
    return local  mapfile      "`mapfile'"
    return local  hierfile     "`hierfile'"
end
