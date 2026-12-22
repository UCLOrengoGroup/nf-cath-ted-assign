include { UNTAR                } from '../../../modules/nf-core/untar/main'
include { TEDLH_DOWNLOADDB     } from '../../../modules/local/tedlh/downloaddb/main'
include { TEDLH_HHBLITS        } from '../../../modules/local/tedlh/hhblits/main'
include { TEDLH_PROCESSRESULTS } from '../../../modules/local/tedlh/processresults/main'

workflow TEDLH {

    take:
    ch_domain_md5 // channel: [ val(meta), path(tsv) ], md5 table per chunk (column 1 domain file name, column 4 sequence)
    version       // string: TED-LH database to download, 'lite' or 'full' (not used when db is given)
    db            // string: folder or .tar.gz with a TED-LH database, or null to download it

    main:

    def ch_db = channel.empty()
    if (!db) {
        //
        // MODULE: Download the TED-LH database from Figshare
        //
        TEDLH_DOWNLOADDB ( version )
        ch_db = TEDLH_DOWNLOADDB.out.db
    } else if (db.toString().endsWith('.tar.gz')) {
        //
        // MODULE: Unpack the TED-LH database
        //
        UNTAR ( [ [ id:'tedlh_db' ], file(db, checkIfExists: true) ] )
        ch_db = UNTAR.out.untar.map { _meta, folder -> folder }
    } else {
        ch_db = channel.value(file(db, type: 'dir', checkIfExists: true))
    }

    //
    // MODULE: Search each domain sequence against the TED-LH profiles
    //
    TEDLH_HHBLITS ( ch_domain_md5, ch_db )

    //
    // MODULE: Assign the CATH superfamily of the best hit that passes the cutoffs
    //
    TEDLH_PROCESSRESULTS ( TEDLH_HHBLITS.out.hhr )

    emit:
    annotations = TEDLH_PROCESSRESULTS.out.annotations // channel: [ val(meta), path(tsv) ], query_id, annotation, match_id, evalue, probability, query_cov, template_cov
    hhr         = TEDLH_HHBLITS.out.hhr                // channel: [ val(meta), path(hhr.gz) ], HHblits reports of the chunk's domains
}
