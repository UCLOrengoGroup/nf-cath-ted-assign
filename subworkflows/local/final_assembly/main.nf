include { TRANSFORMCONSENSUS  } from '../../../modules/local/transformconsensus/main'
include { COLLECTRESULTS      } from '../../../modules/local/collectresults/main'
include { COLLECTRESULTSFINAL } from '../../../modules/local/collectresultsfinal/main'
include { RESTOREFINALRESULTS } from '../../../modules/local/restorefinalresults/main'

workflow FINAL_ASSEMBLY {

    take:
    ch_consensus
    ch_md5
    ch_stride
    ch_merizo
    ch_unidoc
    ch_chainsaw
    ch_globularity
    ch_plddt
    ch_domain_quality
    ch_uniprot
    ch_foldseek
    ch_resmaps // channel: [ val(meta), path(zip) ], residue maps of experimental chunks (empty if none
    ch_contrasted // channel: [ val(meta), path(tsv) ], contrasTED annotations per chunk (empty when skipped)
    ch_foldclass // channel: [ val(meta), path(tsv) ], Foldclass annotations per chunk (empty when skipped)

    main:

    // Collect files for TRANSFORMCONSENSUS module
    ch_consensus
        .map { _meta, consensus -> consensus }
        .collectFile(
            name: 'collected_consensus.tsv',
            sort: { f -> f.name }, // This should keep caching and should make snapshot stable across platforms
            storeDir: "${params.outdir}/ted/consensus"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_consensus_collected }

    ch_md5
        .map { _meta, md5 -> md5}
        .collectFile(
            name: 'collected_md5.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true,
            storeDir: "${params.outdir}/md5"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_md5_collected }

    ch_stride
        .map { _meta, stride -> stride }
        .collectFile(
            name: 'collected_stride.tsv',
            skip: 1,
            sort: { f -> f.name },
            keepHeader: true,
            storeDir: "${params.outdir}/structure_analysis/stride"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_stride_collected }

    //
    // MODULE: Transform consensus output to final output format
    //
    TRANSFORMCONSENSUS (
        ch_consensus_collected,
        ch_md5_collected,
        ch_stride_collected
    )

    // Collect files for COLLECTRESULTS module (segmentation outputs have no header)
    ch_chainsaw
        .map { _meta, chainsaw -> chainsaw }
        .collectFile(
            name: 'collected_chainsaw.tsv',
            sort: { f -> f.name },
            storeDir: "${params.outdir}/ted/chainsaw"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_chainsaw_collected }

    ch_merizo
        .map { _meta, merizo -> merizo }
        .collectFile(
            name: 'collected_merizo.tsv',
            sort: { f -> f.name },
            storeDir: "${params.outdir}/ted/merizo"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_merizo_collected }

    ch_unidoc
        .map { _meta, unidoc -> unidoc }
        .collectFile(
            name: 'collected_unidoc.tsv',
            sort: { f -> f.name },
            storeDir: "${params.outdir}/ted/unidoc"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_unidoc_collected }

    //
    // MODULE: Collect results from segmentation modules (chainsaw, merizo, unidoc)
    //
    COLLECTRESULTS (
        ch_chainsaw_collected,
        ch_merizo_collected,
        ch_unidoc_collected
    )

    // Collect files for COLLECTRESULTSFINAL module
    ch_globularity
        .map { _meta, globularity -> globularity }
        .collectFile(
            name: 'collected_globularity.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true,
            storeDir: "${params.outdir}/structure_analysis/globularity"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_globularity_collected }

    // pLDDT with md5 (gawk output) has no header
    ch_plddt
        .map { _meta, plddt -> plddt }
        .collectFile(
            name: 'collected_plddt_with_md5.tsv',
            sort: { f -> f.name },
            storeDir: "${params.outdir}/structure_analysis/plddt"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_plddt_collected }

    ch_domain_quality
        .map { _meta, domain_quality -> domain_quality }
        .collectFile(
            name: 'collected_domain_quality.csv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true,
            storeDir: "${params.outdir}/structure_analysis/domain_quality"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_domain_quality_collected }

    ch_uniprot
        .map { _meta, uniprot -> uniprot }
        .collectFile(
            name: 'collected_uniprot.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true,
            storeDir: "${params.outdir}/uniprot"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_uniprot_collected }

    ch_foldseek
        .map { _meta, foldseek -> foldseek }
        .collectFile(
            name: 'collected_foldseek.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true,
            storeDir: "${params.outdir}/foldseek"
        )
        .map { file -> tuple( [id:'all'], file ) }
        .set { ch_foldseek_collected }

    // contrasTED is optional: pass an empty input when it was skipped.
    // No storeDir: it would create an empty contrasted/ folder when skipped. The per-chunk
    // annotations are published by CONTRASTED_ANNOTATE, and the calls are in the final table.
    ch_contrasted
        .map { _meta, contrasted -> contrasted }
        .collectFile(
            name: 'collected_contrasted.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true
        )
        .map { file -> tuple( [id:'all'], file ) }
        .ifEmpty( [ [id:'all'], [] ] )
        .set { ch_contrasted_collected }

    // Foldclass is optional too, and handled in the same way
    ch_foldclass
        .map { _meta, foldclass -> foldclass }
        .collectFile(
            name: 'collected_foldclass.tsv',
            sort: { f -> f.name },
            skip: 1,
            keepHeader: true
        )
        .map { file -> tuple( [id:'all'], file ) }
        .ifEmpty( [ [id:'all'], [] ] )
        .set { ch_foldclass_collected }

    // MODULE: Collect results from some modules (globularity, pLDDT, domain quality, uniprot, foldseek, contrasTED, Foldclass)
    COLLECTRESULTSFINAL (
        TRANSFORMCONSENSUS.out.tsv,
        ch_globularity_collected,
        ch_plddt_collected,
        ch_domain_quality_collected,
        ch_uniprot_collected,
        ch_foldseek_collected,
        ch_contrasted_collected,
        ch_foldclass_collected
    )

    // Collect residue maps for experimental structures to restore final results to original PDB numbering
    ch_resmaps
        .map { _meta, resmaps -> resmaps }
        .collect()
        .map { zips -> [ zips ] }
        .set { ch_resmaps_collected }

    //
    // MODULE: Restore final results to original PDB numbering for experimental structures
    //

    RESTOREFINALRESULTS (
        COLLECTRESULTSFINAL.out.tsv.combine( ch_resmaps_collected )
    )

    emit:
    transformed_consensus  = TRANSFORMCONSENSUS.out.tsv     // channel: [ val(meta), path(tsv) ], consensus with md5 and STRIDE counts
    domain_assignments     = COLLECTRESULTS.out.summary     // channel: [ val(meta), path(tsv) ], combined chainsaw/merizo/unidoc choppings
    final_results          = COLLECTRESULTSFINAL.out.tsv    // channel: [ val(meta), path(tsv) ], final per-domain results table
    restored_final_results = RESTOREFINALRESULTS.out.restored_final_results // channel: [ val(meta), path(tsv) ], final table with original PDB numbering (only when experimental structures are present)

}
