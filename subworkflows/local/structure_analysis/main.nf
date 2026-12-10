include { STRIDE                 } from '../../../modules/local/stride/main'
include { MEASUREGLOBULARITY     } from '../../../modules/local/measureglobularity/main'
include { DOMAINQUALITY          } from '../../../modules/local/domainquality/main'
include { PLDDT                  } from '../../../modules/local/plddt/main'
include { GAWK as JOIN_PLDDT_MD5 } from '../../../modules/nf-core/gawk/main'
include { GAWK as NO_PLDDT       } from '../../../modules/nf-core/gawk/main'

workflow STRUCTURE_ANALYSIS {

    take:
    ch_chopped_pdbs // channel: [ val(meta), path(tar.gz) ]
    ch_chopped_pdbs_md5 // channel: [ val(meta), path(md5) ]

    main:

    //
    // MODULE: Caculate STRIDE secondary structure of each domain
    //
    STRIDE (
        ch_chopped_pdbs
    )

    //
    // MODULE: Calculate globularity of each domain
    //
    MEASUREGLOBULARITY (
        ch_chopped_pdbs
    )

    //
    // MODULE: Calculate domain quality of each domain
    //
    DOMAINQUALITY (
        ch_chopped_pdbs
    )

    // Separate experimental and predicted structures for pLDDT calculation, as
    // experimental structures do not have pLDDT values
    // For PDBs:
    ch_chopped_pdbs
        .branch { meta, _tar ->
            experimental: meta.structure_type == 'experimental'
            predicted: meta.structure_type == 'predicted'
        }
        .set { ch_pdbs }

    // For PDB MD5s:
    ch_chopped_pdbs_md5
        .branch { meta, _md5 ->
            experimental: meta.structure_type == 'experimental'
            predicted: meta.structure_type == 'predicted'
        }
        .set { ch_md5 }

    //
    // MODULE: Calculate pLDDT of each predicted domain
    //
    PLDDT (
        ch_pdbs.predicted
    )

    ch_md5.predicted
        .join( PLDDT.out.plddt, failOnMismatch: true, failOnDuplicate: true )
        .map { meta, md5, plddt -> [ meta, [ md5, plddt ], 'tsv' ] }
        .set { ch_join_plddt_md5 }

    //
    // MODULE: Join pLDDT and md5 for each domain
    //
    JOIN_PLDDT_MD5 (
        ch_join_plddt_md5,
        [],
        false
    )

    //
    // MODULE: Set pLDDT to 100 for experimental domains (there's no pLDDT for experimental structures)
    //
    NO_PLDDT (
        ch_md5.experimental.map { meta, md5 -> [ meta, md5, 'tsv' ] },
        [],
        false
    )

    emit:
    stride_output         = STRIDE.out.summary // channel: [ val(meta), path(stride_output) ]
    globularity_output    = MEASUREGLOBULARITY.out.globularity // channel: [ val(meta), path(globularity_output) ]
    domainquality_output  = DOMAINQUALITY.out.domainquality // channel: [ val(meta), path(domain_quality.csv) ]
    join_plddt_md5_output = JOIN_PLDDT_MD5.out.output.mix( NO_PLDDT.out.output ) // channel: [ val(meta), path(tsv) ]
}
