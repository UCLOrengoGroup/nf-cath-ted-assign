process CONTRASTED_ANNOTATE {
    tag "${meta.id}"
    // Loading ProstT5 (pytorch_model.bin, 11 GB) needs more memory than process_single
    label 'process_medium'

    container "quay.io/ecoflowucl/contrasted:1.0.0-7b05148_1"

    input:
    tuple val(meta), path(md5_file), path(pdb_tar)  // md5 table (column 1 file name, column 4 sequence) and the chunk's chopped domain PDBs (tar.gz)
    path(prostt5, stageAs: 'prostt5/*')             // ProstT5 model files (Rostlab/ProstT5 from Hugging Face), loaded locally
    path model_path                                 // ContrasTED projection head, aa3di_s20_seed40_head.pt (sha256 in registry.json)
    path index                                      // CATH S95 reference index, cath_s95_index.pt (sha256 in registry.json)

    output:
    tuple val(meta), path("annotations/${prefix}_annotations.tsv"), emit: annotations
    // safe.directory: the task runs as the host user, but the checkout in the image is owned by root
    tuple val("${task.process}"), val('contrasted'), eval("git -c safe.directory=/opt/contrasted -C /opt/contrasted rev-parse --short HEAD"), emit: versions_contrasted, topic: versions
    // Only the Foldseek binary is copied into the image: if it can't start, the version is empty and the stub test fails
    tuple val("${task.process}"), val('foldseek'), eval("foldseek --help |& sed -n 's/.*Version: //p'"), emit: versions_foldseek, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    # Keep any Hugging Face cache writes in the work directory
    export HF_HOME=\$PWD/.hf_home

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
        output_dir=${prefix}_aa \\
        model_name=\$PWD/prostt5 \\
        local_files_only=true

    # 3Di from the domain PDBs with Foldseek (on PATH in the container), concatenated to AA∥3Di (2048-d)
    mkdir -p ${prefix}_pdbs
    tar -xzf ${pdb_tar} -C ${prefix}_pdbs
    contrasted-build-concat-store \\
        --aa-store ${prefix}_aa \\
        --pdb-dir ${prefix}_pdbs \\
        --output-dir ${prefix}_aa3di \\
        --model-name \$PWD/prostt5

    contrasted-annotate \\
        input=${prefix}.fasta \\
        embedding_dir=${prefix}_aa3di \\
        model_path=\$PWD/${model_path} \\
        index=\$PWD/${index} \\
        output_dir=annotations
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p annotations
    touch annotations/${prefix}_annotations.tsv
    """
}
