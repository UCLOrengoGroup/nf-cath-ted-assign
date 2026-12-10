include { CHOPPDBZIP          } from '../../../modules/local/choppdbzip/main'
include { DOMAINMD5           } from '../../../modules/local/domainmd5/main'
include { RESTOREPDBNUMBERING } from '../../../modules/local/restorepdbnumbering/main'

workflow POST_TED_PROCESSING {

    take:
    ch_consensus  // channel: [ val(meta), path(consensus) ]
    ch_structures // channel: [ val(meta), path(ids), path(zip) ]
    ch_resmaps    // channel: [ val(meta), path(zip) ], renumber chunks of experimental samples


    main:

    // Join the consensus and structures channels to get the zip file for each consensus
    ch_consensus
        .join( ch_structures.map { meta, _ids, zip -> [ meta, zip ] } )
        .set { ch_choppdbzip }

    //
    // MODULE: Chop PDBs into domains
    //
    CHOPPDBZIP (
        ch_choppdbzip
    )

    //
    // MODULE: Generate sequence MD5s for each chopped domain
    //
    DOMAINMD5 (
        CHOPPDBZIP.out.chopped_pdbs
    )

    // Join CHOPPDBZIP.out.chopped_pdbs and ch_resmaps for experimental structures to
    // restore the original PDB numbering of the chopped domains

    CHOPPDBZIP.out.chopped_pdbs
        .filter { meta, _tar -> meta.structure_type == 'experimental' }
        .map { meta, tar -> [ [ meta.id, meta.src_chunk_id ], meta, tar ] }
        .combine( ch_resmaps.map { meta, resmaps -> [ [ meta.id, meta.chunk_id ], resmaps ] }, by: 0 )
        .map { _keycombine, meta, tar, resmaps -> [ meta, resmaps, tar ] }
        .set { ch_restorenumbering }

    //
    // MODULE: Restore original PDB numbering of chopped domains for experimental structures
    //
    RESTOREPDBNUMBERING (
        ch_restorenumbering
    )

    emit:
    chopped_pdb  = CHOPPDBZIP.out.chopped_pdbs // channel: [ val(meta), path(tar.gz) ]
    error_pdb    = CHOPPDBZIP.out.error_pdbs   // channel: [ val(meta), path(tar.gz) ]
    domain_md5   = DOMAINMD5.out.md5           // channel: [ val(meta), path(tsv) ]
    restored_pdb = RESTOREPDBNUMBERING.out.restored_chopped_pdbs_numbering // channel: [ val(meta), path(tar.gz) ]

}
