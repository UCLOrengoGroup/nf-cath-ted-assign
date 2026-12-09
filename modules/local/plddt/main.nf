process PLDDT {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/e5/e52dfd852d996de93b8fbd0e1c1fc6c2a7d06e4c74261684c9b7729708fee82d/data'
        : 'community.wave.seqera.io/library/python:3.10--64aff0e42c81c816'}"

    input:
    tuple val(meta), path(pdb_tar)

    output:
    tuple val(meta), path("*_domain_avg_plddt.tsv"), emit: plddt
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p pdb
    tar -xzf ${pdb_tar} -C pdb

    fetch_avg_plDDT.py \\
        $args \\
        ./pdb \\
        -o ${prefix}_domain_avg_plddt.unsorted.tsv

    sort -k1,1 ${prefix}_domain_avg_plddt.unsorted.tsv > ${prefix}_domain_avg_plddt.tsv
    rm -fr pdb
    """

    stub:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo $args

    touch ${prefix}_domain_avg_plddt.tsv
    """
}
