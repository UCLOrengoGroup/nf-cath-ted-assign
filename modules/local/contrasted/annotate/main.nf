process CONTRASTED_ANNOTATE {
    tag "${meta.id}"
    label 'process_single'

    container "CONTAINER_PLACEHOLDER"

    input:
    tuple val(meta), path(md5_file), path(pdbs)  // md5 table (column 1 file name, column 4 sequence) and the chunk's domain PDBs
    path model_path                              // ContrasTED projection head, aa3di_s20_seed40_head.pt (sha256 in registry.json)
    path index                                   // CATH S95 reference index, cath_s95_index.pt (sha256 in registry.json)

    output:
    tuple val(meta), path("annotations/${prefix}_annotations.tsv"), emit: annotations
    tuple val("${task.process}"), val('contrasted'), eval("git -C /opt/contrasted rev-parse --short HEAD"), emit: versions_contrasted, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    # FASTA from the md5 table: column 1 is the domain file name, column 4 the sequence
    awk -F '\\t' 'NR > 1 {
        pdb = \$1
        sub(/\\.pdb\$/, "", pdb)
        print ">" pdb
        print \$4
    }' ${md5_file} > ${prefix}.fasta

    # ProstT5 amino-acid embeddings (1024-d)
    contrasted-embed \\
        input=${prefix}.fasta \\
        output_dir=${prefix}_aa

    # 3Di from the PDBs with Foldseek (on PATH in the container), concatenated to AA∥3Di (2048-d)
    mkdir -p ${prefix}_pdbs
    cp -L ${pdbs} ${prefix}_pdbs/
    contrasted-build-concat-store \\
        --aa-store ${prefix}_aa \\
        --pdb-dir ${prefix}_pdbs \\
        --output-dir ${prefix}_aa3di

    contrasted-annotate \\
        input=${prefix}.fasta \\
        embedding_dir=${prefix}_aa3di \\
        model_path=${model_path} \\
        index=${index} \\
        output_dir=annotations
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p annotations
    touch annotations/${prefix}_annotations.tsv
    """
}
