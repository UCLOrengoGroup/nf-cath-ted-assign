# nf-core/cathtedassign: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0dev - [unreleased<!-- TODO nf-core: replace with date on release -->]

Initial release of nf-core/cathtedassign, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- [#8](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/8), [#10](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/10), [#11](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/11) - Input preparation: list the structures in each input ZIP archive, split them into chunks, renumber experimental structures (`structure_type` samplesheet column), keep single-model, single-chain proteins within `--min_chain_residues`/`--max_chain_residues`, and fetch UniProt taxonomy for predicted structures
- [#13](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/13) - Length-aware second chunking for segmentation (`--heavy_chunk_size`), with the residue count of each chunk's longest structure (`max_residues`) in `meta`; ruff and pytest checks for the `bin/` scripts
- [#31](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/31) - `CONTRASTED_ANNOTATE` module: CATH superfamily assignment with contrasTED v1.0.0 (ProstT5 AA and Foldseek 3Di embeddings), with its Dockerfile and a stub test
- [#37](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/37) - Real-data and stub nf-tests and `meta.yml` for `FOLDSEEK_PROCESSRESULTS`; pytest for `bin/format_fs_output.py`
- [#44](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/44) - Experimental structures through the whole pipeline: `RESTOREPDBNUMBERING` restores the original chain ID and residue numbering in the chopped domain PDBs (`chopped_pdbs_restored/`), `RESTOREFINALRESULTS` writes `all.restored_final_results.tsv` with the `chopping` column in the original numbering, and `NO_PLDDT` (nf-core `gawk`) sets pLDDT to `100.0000` for experimental domains
- [#40](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/40) - Run contrasTED on the chopped domains (`CONTRASTED` subworkflow), skipped by default (`--skip_contrasted`); `--contrasted_head`, `--contrasted_index` and `--prostt5_model`
- [#47](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/47) - `--contrasted_head` and `--contrasted_index` default to the contrasTED release `model-assets-v1`
- [#48](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/48) - contrasTED columns in the final results (`contrasted_annotation`, `contrasted_distance`)
- [#55](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/55) - CATH superfamily assignment from sequence with the TED-LH profile HMMs (`TEDLH` subworkflow), lite or full version (`--tedlh_version`, `--tedlh_db`), with settable cutoffs (`--tedlh_evalue`, `--tedlh_min_coverage`) and `tedlh_` columns in the final results. Skipped by default (`--skip_tedlh`)

### `Fixed`

- [#51](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/51) - contrasTED loads ProstT5 from `model.safetensors` (Hugging Face revision `af1c846`) instead of `pytorch_model.bin`: seconds instead of about 25 minutes per load, with identical results. A `--prostt5_model` folder must now contain `model.safetensors`
- [#52](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/52) - contrasTED container: Foldseek could not start (`libatomic1` and `libgomp1` missing), so contrasTED failed at its 3Di step. New image `1.0.0-7b05148_1`; the module now reports the Foldseek version, so the stub test catches this
- [#20](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/20) - README states that the pipeline is in development and not an nf-core pipeline, and drops the nf-core branding

- [#12](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/12) - Run nf-test on GitHub-hosted runners; fix `nf-core pipelines lint` failures; remove `--debug` (use `--max_entries` on its own)
- [#44](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/44) - `PREPARE_INPUT` keeps the original chunk ID in the `meta` of the length-aware chunks, so they can be joined with the residue maps of experimental structures

### `Dependencies`

- [#17](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/pull/17) - Update to the nf-core/tools 4.2.1 template (nf-schema 2.7.3, nft-utils 1.2.1)

### `Deprecated`
