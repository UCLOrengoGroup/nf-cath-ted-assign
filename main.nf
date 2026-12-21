#!/usr/bin/env nextflow
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    nf-core/cathtedassign
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    Github : https://github.com/nf-core/cathtedassign
    Website: https://nf-co.re/cathtedassign
    Slack  : https://nfcore.slack.com/channels/cathtedassign
----------------------------------------------------------------------------------------
*/

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS / WORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { CATHTEDASSIGN  } from './workflows/cathtedassign'
include { PIPELINE_INITIALISATION } from './subworkflows/local/utils_nfcore_cathtedassign_pipeline'
include { PIPELINE_COMPLETION     } from './subworkflows/local/utils_nfcore_cathtedassign_pipeline'

//
// From Nextflow 26.04 (strict syntax), command-line params arrive as strings: `--chunk_size 2` gives "2",
// and `--validate_params false` gives "false", which counts as true. Values from config files or
// -params-file keep their types. Convert the integer and boolean params before using them.
//
def asInteger(value) { value instanceof String ? value as Integer : value }
def asBoolean(value) { value instanceof String ? value.toBoolean() : value }

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    NAMED WORKFLOWS FOR PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// WORKFLOW: Run main analysis pipeline depending on type of input
//
workflow NFCORE_CATHTEDASSIGN {

    take:
    samplesheet // channel: samplesheet read in from --input

    main:

    //
    // WORKFLOW: Run pipeline
    //
    CATHTEDASSIGN (
        samplesheet,
        asInteger(params.chunk_size),
        asInteger(params.heavy_chunk_size),
        asInteger(params.max_entries),
        asInteger(params.min_chain_residues),
        asInteger(params.max_chain_residues),
        params.merizo_weights,
        params.foldseek_db,
        params.foldseek_lookup,
        asInteger(params.foldseek_chunks_per_batch),
        asBoolean(params.skip_contrasted),
        params.prostt5_model,
        params.contrasted_head,
        params.contrasted_index,
        params.multiqc_config,
        params.multiqc_logo,
        params.multiqc_methods_description,
        params.outdir,
    )
    emit:
    multiqc_report = CATHTEDASSIGN.out.multiqc_report // channel: /path/to/multiqc_report.html
}
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow {

    main:
    //
    // SUBWORKFLOW: Run initialisation tasks
    //
    PIPELINE_INITIALISATION (
        asBoolean(params.version),
        asBoolean(params.validate_params),
        asBoolean(params.monochrome_logs),
        args,
        params.outdir,
        params.input,
        params.help,
        asBoolean(params.help_full),
        asBoolean(params.show_hidden)
    )

    //
    // WORKFLOW: Run main workflow
    //
    NFCORE_CATHTEDASSIGN (
        PIPELINE_INITIALISATION.out.samplesheet
    )
    //
    // SUBWORKFLOW: Run completion tasks
    //
    PIPELINE_COMPLETION (
        params.email,
        params.email_on_fail,
        asBoolean(params.plaintext_email),
        params.outdir,
        asBoolean(params.monochrome_logs),
        NFCORE_CATHTEDASSIGN.out.multiqc_report
    )
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
