process FOLDCLASS_SEARCH {
    tag "${meta.id}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/43/43a45662f89ce3e5f30eb38885e0a0b07d83b9bfe908db4f129e134b7639f9c0/data'
        : 'community.wave.seqera.io/library/tmalign_numpy_python_pytorch-cpu:9c1ded907484d4a3'}"

    // Foldclass: https://doi.org/10.1093/bioinformatics/btaf277 (code: https://github.com/psipred/ted-tools)
    // Used as in TED: https://doi.org/10.1126/science.adq4946
    input:
    tuple val(meta), path(pdb_tar) // chopped domain PDBs of one segmentation chunk (tar.gz)
    path model                     // Foldclass weights (FINAL_foldclass_model.pt)
    path db                        // embeddings of the CATH domains (.pt)
    path index                     // names, coordinates and sequences of the CATH domains (.targets)
    path cath_list                 // CATH codes of the domains (CathDomainList format)

    output:
    tuple val(meta), path("*_foldclass.tsv"), emit: annotations
    tuple val("${task.process}"), val('python'), eval("python3 --version | sed 's/Python //'"), emit: versions_python, topic: versions
    tuple val("${task.process}"), val('pytorch'), eval("python3 -c 'import torch; print(torch.__version__)'"), emit: versions_pytorch, topic: versions
    tuple val("${task.process}"), val('tmalign'), eval("TMalign -v | sed -n 's/.*TM-align (Version \\([0-9]*\\)).*/\\1/p'"), emit: versions_tmalign, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir pdbs
    tar -xzf ${pdb_tar} -C pdbs

    run_foldclass.py \\
        ${args} \\
        --threads ${task.cpus} \\
        --model ${model} \\
        --db ${db} \\
        --index ${index} \\
        --cath-list ${cath_list} \\
        --output ${prefix}_foldclass.tsv \\
        pdbs

    rm -r pdbs
    """

    stub:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo ${args}

    touch ${prefix}_foldclass.tsv
    """
}
