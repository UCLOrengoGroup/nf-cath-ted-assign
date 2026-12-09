process DOMAINMD5 {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/b9/b90d7f733a0490f6df2b0af537a091f3dfb9b3e350fb18ea5ea47991a03cd53c/data'
        : 'community.wave.seqera.io/library/cath-af-cli_python_biopython_numpy_pruned:62cc82e8c702d323'}"

    input:
    tuple val(meta), path(pdb_tar)

    output:
    tuple val(meta), path("*_output.tsv"), emit: md5
    tuple val("${task.process}"), val('cath-alphaflow'), eval("python -c 'import importlib.metadata as m; print(m.version(\"cath-alphaflow\"))'"), topic: versions, emit: versions_cathalphaflow

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p pdb
    tar -xzf $pdb_tar -C pdb

    cath-af-cli \\
    pdb-to-md5 \\
    -d ./pdb \\
    -o ${prefix}_output_tmp.tsv

    dos2unix \\
    -n ${prefix}_output_tmp.tsv ${prefix}_output.unsorted.tsv || tr -d '\\r' < ${prefix}_output_tmp.tsv > ${prefix}_output.unsorted.tsv

    head -n 1 ${prefix}_output.unsorted.tsv > ${prefix}_output.tsv
    tail -n +2 ${prefix}_output.unsorted.tsv | sort >> ${prefix}_output.tsv
    rm -rf pdb
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}_output.tsv
    """
}
