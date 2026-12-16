process RESTOREFINALRESULTS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/a3/a3f1df1b7ac21563fc24563abb8de5df497c50e5b7bc186b1780cb0320c1af9d/data'
        : 'community.wave.seqera.io/library/python:3.13.16--0e261d9000df13f5'}"

    input:
    tuple val(meta), path(final_results), path(resmaps)

    output:
    tuple val(meta), path("*.restored_final_results.tsv"), emit: restored_final_results
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //"'), topic: versions, emit: versions_python

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # Each zip holds flat <pdb_id>_resmap.tsv files; extract them all into one directory
    mkdir -p resmaps
    for zip in ${resmaps}; do
        python3 -m zipfile -e "\$zip" resmaps/
    done

    restore_final_results.py \\
        $args \\
        --final_results $final_results \\
        --resmap_dir resmaps \\
        --output ${prefix}.restored_final_results.tsv

    rm -rf resmaps
    """

    stub:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo $args

    touch ${prefix}.restored_final_results.tsv
    """
}
