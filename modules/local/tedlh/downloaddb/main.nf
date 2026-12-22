// Download the TED-LH profile HMM database (TED Library of HMMs) from Figshare
// Data:  https://doi.org/10.6084/m9.figshare.28531754
// Paper: https://doi.org/10.1093/bioinformatics/btag470
process TEDLH_DOWNLOADDB {
    tag "${version}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/a3/a3f1df1b7ac21563fc24563abb8de5df497c50e5b7bc186b1780cb0320c1af9d/data'
        : 'community.wave.seqera.io/library/python:3.13.16--0e261d9000df13f5'}"

    input:
    val version // 'lite' (1.4 GB) or 'full' (7.5 GB to download, several times that unpacked)

    output:
    path "tedlh_${version}", emit: db
    tuple val("${task.process}"), val('tedlh'), val('1.2'), emit: versions_tedlh, topic: versions
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    download_tedlh.py \\
        --version ${version} \\
        --outdir tedlh_${version}
    """

    stub:
    """
    mkdir tedlh_${version}
    touch tedlh_${version}/tedlh_${version}_{a3m,cs219,hhm}.{ffdata,ffindex}
    """
}
