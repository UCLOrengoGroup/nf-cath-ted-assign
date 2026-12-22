# nf-core/cathtedassign: Output

## Introduction

This document describes the output produced by the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data using the following steps:

- [Input preparation](#input-preparation) - Validate input structures, renumber experimental structures and fetch UniProt taxonomy, Foldseek database, and Merizo weights
- [TED segmentation](#ted-segmentation) - Segment protein structures into domains using three different tools:
  - Merizo - Domain segmentation using invariant point attention
  - Chainsaw - Domain segmentation using convolutional neural networks
  - UniDoc - Domain parsing from inter-residue distance matrix

  The three predictions are then combined into a consensus, which keeps domains that at least two of the three methods agree on.

- [Post-TED processing](#post-ted-processing) - Chop protein structures into domains based on the consensus boundaries, and calculate an MD5 hash for each chopped domain
- [Structure analysis](#structure-analysis) - Analyse each chopped domain:
  - STRIDE - Secondary structure
  - Globularity - Packing density and normalised radius of gyration
  - Domain quality - Whether the domain can be split any further, and how domain-like it is (from 0 to 1, higher is more domain-like)
  - pLDDT - Average per-residue model confidence of each domain (from 0 to 100, higher is more confident; predicted structures only)
- [Foldseek](#foldseek) - Search each domain against CATH to assign a superfamily
- [Final assembly](#final-assembly) - Parse results and collect them in summary tables
- [contrasTED](#contrasted) - Assign a CATH superfamily to each chopped domain (when run without `--skip_contrasted`)
- [TED-LH](#ted-lh) - Assign a CATH superfamily to each chopped domain from its sequence (when run without `--skip_tedlh`)
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

> [!WARNING]
> Experimental structures have no pLDDT, since pLDDT is a confidence produced by structure predictors such as AlphaFold. For these structures the pipeline skips the pLDDT step and sets the score to `100.0000` for every domain (in `structure_analysis/no_plddt_with_md5/`), so pLDDT thresholds have no effect on them.

### Input preparation

Structures from each input ZIP archive are processed in chunks of `--chunk_size` structures. Output file names start with `<file_id>_<chunk>`.

<details markdown="1">
<summary>Output files</summary>

- `prepare_input/filter/`
  - `*.filter_metadata.tsv`: one row per structure with `status` (`accepted` or `rejected`), the rejection `reason`, and model, chain and residue counts. Only accepted structures are analysed further.
- `prepare_input/renumber/` (experimental structures only)
  - `*.resmaps.zip`: one `<id>_resmap.tsv` per structure, mapping the new residue numbers (from 1, chain `A`) back to the original chain, residue number and insertion code.
  - `*.renumber_errors.tsv`: structures that could not be renumbered, with the reason (for example, more than one protein chain).
- `prepare_input/uniprot/` (predicted structures only)
  - `*.uniprot_data.tsv`: UniProt proteome and taxonomy information for each accession, retrieved from the UniProt REST API.

</details>

### TED segmentation

Per-chunk outputs are named `<file_id>_<chunk>_*`. The `collected_*.tsv` files concatenate all chunks and are written during [final assembly](#final-assembly).

<details markdown="1">
<summary>Output files</summary>

- `ted/merizo/`
  - `*_chopping_merizo_sorted.txt`: Merizo domain boundaries for each structure.
  - `*_chopping_merizo.log`: Merizo log.
  - `collected_merizo.tsv`: Merizo domain boundaries for all structures.
- `ted/chainsaw/`
  - `*_chopping_chainsaw_sorted.txt`: Chainsaw domain boundaries for each structure.
  - `*_chopping_chainsaw.log`: Chainsaw log.
  - `collected_chainsaw.tsv`: Chainsaw domain boundaries for all structures.
- `ted/unidoc/`
  - `*_chopping_unidoc_sorted.txt`: UniDoc domain boundaries for each structure.
  - `*_chopping_unidoc.log`: UniDoc log.
  - `collected_unidoc.tsv`: UniDoc domain boundaries for all structures.
- `ted/consensus/`
  - `*_consensus_sorted.tsv`: consensus domain boundaries (`chopping`) and consensus level for each structure.
  - `*_consensus.tsv.changed.txt`: structures whose boundaries were changed while building the consensus.
  - `collected_consensus.tsv`: consensus domain boundaries for all structures.

</details>

Boundaries are written as `start-end` residue ranges, with `_` joining the segments of a discontinuous domain and `,` separating domains (for example `1-51_289-388,53-287`). <!-- Double check -->

### Post-TED processing

<details markdown="1">
<summary>Output files</summary>

- `chopped_pdbs/`
  - `*_chopped_pdbs.tar.gz`: one PDB file per consensus domain, named `<structure>_<domain number>.pdb` (for example `A0A009DWJ5_01.pdb`).
- `chopped_pdbs_restored/` (experimental structures only)
  - `*_restored_chopped_pdbs.tar.gz`: the same domain PDB files with the original chain ID and residue numbering restored.
- `errors/`
  - `*_empty_file_error.tar.gz`: domains that produced an empty PDB file when chopped.
- `md5/`
  - `*_output.tsv`: chain, MD5 hash and sequence of each domain.
  - `collected_md5.tsv`: MD5 hashes for all structures.

</details>

> [!NOTE]
> Experimental structures are segmented and chopped after renumbering, so files in `chopped_pdbs/` use the renumbered coordinates (chain `A`, residues from 1). Use `chopped_pdbs_restored/` for the original numbering.

### Structure analysis

<details markdown="1">
<summary>Output files</summary>

- `structure_analysis/stride/`
  - `*_stride_batch.summary`: secondary structure element counts per domain (helices, strands, turns) per chunk.
  - `collected_stride.tsv`: secondary structure counts for all domains.
- `structure_analysis/globularity/`
  - `*_domain_globularity.tsv`: packing density and normalised radius of gyration per domain per chunk.
  - `collected_globularity.tsv`: globularity for all domains.
- `structure_analysis/domain_quality/`
  - `*_domain_quality.csv`: two quality checks per domain per chunk. `Dom_Domain_Count` is `True` if the domain cannot be split into smaller domains. `DomQual` scores how domain-like the structure is, from 0 to 1 (higher is better).
  - `collected_domain_quality.csv`: domain quality for all domains.
- `structure_analysis/plddt/`
  - `*_domain_avg_plddt.tsv` (predicted structures only): pLDDT per domain per chunk.
  - `collected_plddt_with_md5.tsv`: pLDDT and MD5 hash for all domains. Experimental structures appear with a pLDDT of `100.0000`.
- `structure_analysis/plddt_with_md5/` (predicted structures only)
  - `*.tsv`: average pLDDT and MD5 hash per domain per chunk.
- `structure_analysis/no_plddt_with_md5/` (experimental structures only)
  - `*.tsv`: placeholder pLDDT of `100.0000` and MD5 hash per domain per chunk.

</details>

### Foldseek

<details markdown="1">
<summary>Output files</summary>

- `foldseek/easysearch/`
  - `*.m8`: raw Foldseek hits of each domain against the CATH database.
- `foldseek/processresults/`
  - `*_foldseek_parsed_results.tsv`: best CATH match per domain with E-value, TM-score, coverage and match type.
- `foldseek/`
  - `collected_foldseek.tsv`: parsed Foldseek results for all chunks.

</details>

### Final assembly

<details markdown="1">
<summary>Output files</summary>

- `uniprot/`
  - `collected_uniprot.tsv`: UniProt information for all strcutures.
- `transformconsensus/`
  - `all_transformed_consensus.tsv`: consensus domains with MD5 hash, residue and segment counts, and secondary structure counts.
- `collectresults/`
  - `all_domain_assignments.tsv`: Chainsaw, Merizo and UniDoc boundaries side by side for each structure.
- `collectresultsfinal/`
  - `all_final_results.tsv`: final per-domain table, combining the consensus with globularity, pLDDT, domain quality, UniProt and Foldseek results. Experimental structures use the renumbered coordinates in the `chopping` column.
- `restorefinalresults/` (only when the run includes experimental structures)
  - `all.restored_final_results.tsv`: the final table with the `chopping` column of experimental structures converted back to the original residue numbering for experimental structures. Predicted structures are unchanged. Use this table instead of `all_final_results.tsv` when the run includes experimental structures.

</details>

### contrasTED

Only produced when contrasTED is run (see [usage](usage.md#contrasted)). The final results table then gains `contrasted_annotation` (CATH superfamily) and `contrasted_distance`, joined on the domain ID.

<details markdown="1">
<summary>Output files</summary>

- `contrasted/annotations/`
  - `<file_id>_<chunk>_annotations.tsv`: one file per segmentation chunk. The nearest CATH S95 domain's superfamily for each chopped domain, with columns `query_id` (domain), `predicted_annotation` (CATH superfamily) and `distance`.

</details>

### TED-LH

Only produced when TED-LH is run (see [usage](usage.md#ted-lh)). The final results table then gains the columns below with the prefix `tedlh_`, joined on the domain ID.

<details markdown="1">
<summary>Output files</summary>

- `tedlh/annotations/`
  - `<file_id>_<chunk>_tedlh.tsv`: one file per segmentation chunk, with one row per domain:
    - `query_id`: domain.
    - `annotation`: CATH superfamily, or `unknown` if no hit passes the cutoffs.
    - `match_id`: the hit, as superfamily, CATH domain and TED-LH profile. For `unknown` domains, the best hit that was rejected.
    - `evalue` and `probability`: HHblits E-value and probability (0 to 100).
    - `query_cov` and `template_cov`: fraction of the domain and of the profile covered by the hit.
- `tedlh/hhblits/`
  - `<file_id>_<chunk>.hhr.gz`: the HHblits reports for all domains in the chunk.

</details>

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML file that can be viewed in your web browser.
  - `multiqc_data/`: directory containing parsed statistics from the different tools used in the pipeline.
  - `multiqc_plots/`: directory containing static images from the report in various formats.

</details>

[MultiQC](http://multiqc.info) is a visualization tool that generates a single HTML report summarising all samples in your project. Most of the pipeline QC results are visualised in the report and further statistics are available in the report data directory.

Results generated by MultiQC collate pipeline QC from supported tools e.g. FastQC. The pipeline has special steps which also allow the software versions to be reported in the MultiQC output for future traceability. For more information about how to use MultiQC reports, see <http://multiqc.info>.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Reports generated by Nextflow: `execution_report.html`, `execution_timeline.html`, `execution_trace.txt` and `pipeline_dag.dot`/`pipeline_dag.svg`.
  - Reports generated by the pipeline: `pipeline_report.html`, `pipeline_report.txt` and `software_versions.yml`. The `pipeline_report*` files will only be present if the `--email` / `--email_on_fail` parameter's are used when running the pipeline.
  - Reformatted samplesheet files used as input to the pipeline: `samplesheet.valid.csv`.
  - Parameters used by the pipeline run: `params.json`.

</details>

[Nextflow](https://docs.seqera.io/platform-cloud/reports/overview) provides excellent functionality for generating various reports relevant to the running and execution of the pipeline. This will allow you to troubleshoot errors with the running of the pipeline, and also provide you with other information such as launch commands, run times and resource usage.
