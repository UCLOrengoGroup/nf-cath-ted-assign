include { CONTRASTED_ANNOTATE } from '../../../modules/local/contrasted/annotate/main'

workflow CONTRASTED {

    take:
    ch_chopped_pdbs // channel: [ val(meta), path(tar.gz) ], chopped domain PDBs per segmentation chunk
    ch_domain_md5   // channel: [ val(meta), path(tsv) ], md5 table per chunk (pdb_file, chain, md5, sequence)
    ch_prostt5      // channel: [ path(file), ... ], ProstT5 model files (config, weights, tokenizer)
    ch_head         // channel: path(pt), contrasTED projection head
    ch_index        // channel: path(pt), contrasTED CATH reference index

    main:

    // Pair each chunk's md5 table with its chopped domain PDBs
    ch_domain_md5
        .join( ch_chopped_pdbs )
        .set { ch_annotate_input }

    //
    // MODULE: Assign a CATH superfamily to each domain with contrasTED
    //
    CONTRASTED_ANNOTATE (
        ch_annotate_input,
        ch_prostt5,
        ch_head,
        ch_index
    )

    emit:
    annotations = CONTRASTED_ANNOTATE.out.annotations // channel: [ val(meta), path(tsv) ], query_id, predicted_annotation, distance
}
