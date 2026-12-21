# nf-core/cathtedassign: Usage

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

This pipeline annotates protein structures with CATH/TED domains. Structures are supplied as ZIP archives of PDB files, for example AlphaFold DB models or PDB entries.

## Samplesheet input

You will need to create a samplesheet listing the ZIP archives to analyse. Use this parameter to specify its location. It has to be a comma-separated file with a header row and the columns shown below.

```bash
--input '[path to samplesheet file]'
```

```csv title="samplesheet.csv"
file_id,zip_file,structure_type
afdb_shard_1,/path/to/afdb_shard_1.zip,predicted
afdb_shard_2,/path/to/afdb_shard_2.zip,predicted
pdb_entries,/path/to/pdb_entries.zip,experimental
```

| Column           | Description                                                                                                                                                                                     |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `file_id`        | Unique name for the archive. Cannot contain spaces.                                                                                                                                             |
| `zip_file`       | Path or URL to a ZIP archive with extension `.zip`. Each structure must be a `<id>.pdb` file at the top level of the archive; the file name (without `.pdb`) is used as the structure ID.       |
| `structure_type` | Optional. `predicted` (default) for predicted models such as AlphaFold DB, or `experimental` for experimentally determined structures. See [Experimental structures](#experimental-structures). |

Each structure must be a single model with a single protein chain. Structures that fail these checks, or whose length is outside `--min_chain_residues` and `--max_chain_residues`, are skipped and reported in `prepare_input/filter/` (see the [output documentation](output.md)).

An [example samplesheet](../assets/samplesheet.csv) has been provided with the pipeline.

### Experimental structures

Predicted and experimental archives can be mixed in the same run. Structures marked `experimental` are handled differently:

- **Renumbering:** before segmentation, each experimental structure's its chain is renamed `A`, and its residues are renumbered from 1. The pipeline records each residue's original chain ID, residue number and insertion code, so the original numbering can be restored later.
- **Restored numbering:** chopped domain PDB files and the final results table are converted back to the original numbering, in `chopped_pdbs_restored/` and `restorefinalresults/`. Intermediate files use the renumbered coordinates.
- **No pLDDT:** pLDDT is a confidence score from structure predictors. The pLDDT step is skipped and every domain gets a placeholder score of `100.0000`.
- **No UniProt lookup:** UniProt proteome and taxonomy information is only retrieved for predicted structures, so these columns are empty for experimental structures.

## contrasTED

contrasTED assigns a CATH superfamily to each chopped domain. It is skipped by default for now. To run it, add `--skip_contrasted false`.

Its projection head and CATH S95 index are downloaded from the contrasTED release [`model-assets-v1`](https://github.com/dmmiller597/contrasted/releases/tag/model-assets-v1). To use local copies instead, give `--contrasted_head /path/to/aa3di_s20_seed40_head.pt` and `--contrasted_index /path/to/cath_s95_index.pt`.

contrasTED also needs the ProstT5 model (about 11 GB). By default it is downloaded from Hugging Face at a pinned revision on each new run. To download it once and reuse it, give the local folder with `--prostt5_model`. The folder must contain `model.safetensors` (a download of the older revision `d7d097d` has only `pytorch_model.bin`):

```bash
hf download Rostlab/ProstT5 --revision af1c8468b4d20bd4e5ea99babdaab08dc941b791 --local-dir /path/to/ProstT5
```

## Foldclass

[Foldclass](https://doi.org/10.1093/bioinformatics/btaf277) assigns a CATH topology (fold, such as `3.40.50`) to each chopped domain from its structure. It is an optional alternative to the other methods, and is skipped by default. To run it, add `--skip_foldclass false`.

It is used as in [TED](https://doi.org/10.1126/science.adq4946): the CATH domain with the most similar Foldclass embedding is aligned to the query domain with TM-align. The query gets the topology of that domain if the TM-score, normalised by the length of the query, is above `--foldclass_min_tmscore` (default `0.5`, the value used in TED). Other domains are `unknown`. It does not assign superfamilies.

The cutoff matters most for domains whose fold is not in CATH. In a test with 800 CATH domains, after removing their close relatives (S35 cluster) or their whole fold from the database:

| `--foldclass_min_tmscore` | Fold in the database: right | Fold in the database: wrong | Fold not in the database: wrong |
| ------------------------- | --------------------------- | --------------------------- | ------------------------------- |
| `0.5` (default)           | 83%                         | 1.5%                        | 15%                             |
| `0.6`                     | 76%                         | 0.9%                        | 4%                              |
| `0.7`                     | 62%                         | 0.6%                        | 1%                              |

Foldclass was trained on CATH v4.3, so it may do less well on new proteins than in this test.

The database covers CATH v4.4.0 (S95), classes 1 to 3, and is about 190 MB. It is downloaded on each new run. To use local copies, give `--foldclass_db`, `--foldclass_index` and `--foldclass_model`. CATH codes are read from `--foldseek_lookup`.

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run UCLOrengoGroup/nf-cath-ted-assign --input ./samplesheet.csv --outdir ./results  -profile docker
```

This will launch the pipeline with the `docker` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run UCLOrengoGroup/nf-cath-ted-assign -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
outdir: './results/'
<...>
```

You can also generate such `YAML`/`JSON` files via [nf-core/launch](https://nf-co.re/launch).

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull UCLOrengoGroup/nf-cath-ted-assign
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [releases page](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
  - Part of nf-test. Run with `nf-test test --tag pipeline -profile +docker/+conda/+singulairty`
- `test_154`
  - A profile with a complete configuration for automated testing
  - Inlcude links to 154 benchmark test data
  - Part of nf-test. Run with `nf-test test --tag pipeline_154_benchmark -profile +docker/+conda/+singulairty`
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please open a [GitHub issue](https://github.com/UCLOrengoGroup/nf-cath-ted-assign/issues).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
