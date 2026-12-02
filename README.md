# hcc: CMS Hierarchical Condition Categories for Stata

`hcc` is a Stata command that turns ICD-10-CM diagnosis codes into **CMS-HCC (V28) condition flags**. It applies the **CMS hierarchies** and creates the **number of HCCs** and a **grouped HCC count (0, 1, 2, 3, 4+)** for each patient, episode or discharge.

It works with any diagnosis data layout:

- **Medicare claims** (carrier, inpatient, outpatient; `icd_dgns_cd1`–`icd_dgns_cd25`)
- **HCUP** databases such as State Inpatient Databases (`I10_DX1`–`I10_DX30`)
- **EHR extracts** (one row per patient-diagnosis, codes with or without dots)

The mapping, hierarchy and label tables are plain CSV files. You can replace them with the official CMS mapping, or with another model version.

---

## Installation

From Stata (version 15 or later):

```stata
net install hcc, from("https://raw.githubusercontent.com/BrookMartin/HCC/main/") replace
help hcc
```

Or download the repository and put these files in the same folder on your adopath (for example, your PERSONAL folder; type `sysdir` to find it):

| File | Contents |
|---|---|
| `hcc.ado` | the command |
| `hcc.sthlp` | help file |
| `hcc_v28_map.csv` | ICD-10-CM code or code prefix → HCC (`code,hcc`) |
| `hcc_v28_hier.csv` | hierarchies: HCC present → HCCs set to 0 (`hcc,drops`) |
| `hcc_v28_labels.csv` | HCC labels (`hcc,label`) |

---

## Syntax

```stata
hcc dxvars [if] [in], id(varlist) [options]
```

| Option | Description |
|---|---|
| `id(varlist)` | **required**; the unit of analysis (e.g., `bene_id`, `rowid`, `KEY`, `mrn episode`) |
| `mapfile(file)` | code→HCC map (.csv or .dta); default `hcc_v28_map.csv` |
| `mapvars(code hcc)` | names of the code and HCC columns in `mapfile()`; default = first two columns |
| `hierfile(file)` | hierarchy file; default `hcc_v28_hier.csv` |
| `labfile(file)` | label file; default `hcc_v28_labels.csv` |
| `prefix(name)` | prefix for flag variables; default `HCC` (`HCC17`, `HCC18`, …) |
| `count(name)` | count variable; default `hcc_count` |
| `grouped(name)` | grouped count (0, 1, 2, 3, 4+); default `hcc_grp` |
| `nohier` | do not apply hierarchies |
| `nolabel` | do not attach HCC labels |

**The data in memory are replaced by one observation per `id`.** Ids whose codes match no HCC are kept, with all flags set to 0. Restrict the data to your lookback window *before* calling `hcc`, then merge the result back on `id`.

Stored results: `r(N_ids)`, `r(N_codes)`, `r(N_mapped)`, `r(N_with_hcc)`, `r(hccvars)`, `r(mapfile)`, `r(hierfile)`.

---

## Examples

**Medicare claims, 180-day lookback before an index date (index day excluded)**

```stata
use partb_claims, clear                              // bene_id clm_from_dt icd_dgns_cd1-12
append using inpatient_claims outpatient_claims
joinby bene_id using cohort                          // bene_id rowid indexdt
keep if inrange(clm_from_dt, indexdt - 180, indexdt - 1)
hcc icd_dgns_cd*, id(rowid)
merge 1:1 rowid using cohort
foreach v of varlist HCC* hcc_count hcc_grp {
    replace `v' = 0 if missing(`v')                  // cohort members with no claims in the window
}
```

**HCUP State Inpatient Database (one row per discharge)**

```stata
use sid_core, clear
hcc I10_DX1-I10_DX30, id(KEY) prefix(hcc_) count(n_hcc) grouped(n_hcc_grp)
```

**EHR problem list (long format, codes with dots)**

```stata
use problem_list, clear                              // mrn icd10_code dx_date surgery_date
hcc icd10_code if dx_date < surgery_date, id(mrn)
```

**Official CMS mapping instead of the bundled map**

Save the CMS "ICD-10 Mappings" spreadsheet (from the CMS Risk Adjustment page) as a CSV file. Then point `hcc` at it. HCC values written as `HCC17` or `17` are both accepted, and codes with no V28 HCC are ignored.

```stata
hcc icd_dgns_cd*, id(rowid) mapfile("2026 Midyear_Final ICD-10-CM Mappings.csv") ///
    mapvars(diagnosiscode cmshccmodelcategoryv28)
```

(`import delimited` lower-cases column names and removes spaces. Run `import delimited` on the file once to see the exact names.)

---

## How it works

1. **Clean.** Diagnosis codes and map codes are upper-cased, and dots and blanks are removed. So `I50.9`, `I509` and `i50.9` are treated the same.
2. **Map by prefix.** Each map code matches any diagnosis that *starts with* it. A map row `B20` matches `B20` and every code beginning with `B20`. A full code (e.g., `S72141A`) matches only itself. One code can map to more than one HCC (e.g., E11.52 → HCC 37 and HCC 263).
3. **Pool.** Flags are pooled across all diagnosis variables and all rows of each `id`.
4. **Apply hierarchies.** For each HCC present, the HCCs it supersedes are set to 0. Rules run in ascending order of the dominant HCC, as in the CMS software. Example: HCC 17 (metastatic cancer) supersedes HCCs 18–23.
5. **Count.** `hcc_count` is the number of HCCs left after hierarchies. `hcc_grp` is `min(hcc_count, 4)`, labelled 0, 1, 2, 3, 4+.

---

## Important notes

- **ICD-10-CM only.** The bundled map is for ICD-10-CM. Remove ICD-9-CM codes before calling `hcc` (claims before October 2015, or EHR data that spans that date). Once dots are removed, some ICD-9 codes look like ICD-10 prefixes. For example, ICD-9 E800 (railway accident) would match ICD-10 E80.0 (porphyria). Use `icd_dgns_vrsn_cd*` in CMS files or the `I10_` variables in HCUP.
- **Clean codes first.** Codes with extra text (e.g., `ICD10:I50.9`) or a present-on-admission flag attached won't match correctly.
- **Diagnosis variables must be strings.**
- **Not a risk score.** `hcc` produces condition flags and counts for comorbidity adjustment. It does not compute RAF scores (no coefficients or demographic terms). CMS age and sex edits to the mapping are not applied.
- **Bundled map.** `hcc_v28_map.csv` holds 8,089 code and prefix rows covering all 115 V28 payment HCCs. It was compiled for research use. For publication or regulatory work, use the official CMS mapping for the relevant payment year via `mapfile()`.
- **Hierarchies.** `hcc_v28_hier.csv` follows the CMS V28 hierarchy table. Each row is read as "if HCC *h* is present, set these HCCs to 0." A common mistake in hand-written code is to apply this backwards, which keeps the *least* severe condition.

---

## Testing

`hcc_test.do` builds small **synthetic** datasets (no patient data) and checks:

- the hierarchies (17 over 23; 63 over 64 and 202; 191 over 253; 397 over 202)
- dual mapping, and codes with and without dots or in lower case
- pooling across rows, and ids with no codes
- the 4+ group, `nohier`, custom names, `if`, multiple id variables
- a user-supplied CMS-style map, and error handling

From the repository root:

```stata
do hcc_test.do
```

It ends with `hcc tests: all N passed`, or exits with an error listing the failures.

---

## Citation

If you use `hcc` in published work, please cite:

> Martin B. hcc: CMS Hierarchical Condition Categories for Stata. Version 1.0.1. 2026. https://github.com/BrookMartin/HCC

## License

Add a license file (e.g., MIT) to the repository to set reuse terms.

## Disclaimer

Not affiliated with or endorsed by CMS. Check the mapping against the official CMS files for your payment or service year.
