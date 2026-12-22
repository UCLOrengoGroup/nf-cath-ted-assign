// Search domain sequences against TED-LH (TED Library of HMMs) with HHblits from HH-suite3
// TED-LH:   https://doi.org/10.1093/bioinformatics/btag470
// HH-suite: https://github.com/soedinglab/hh-suite
// The nf-core hhsuite/hhblits module runs one query per task, so this one loops over a chunk's domains
process TEDLH_HHBLITS {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/hhsuite:3.3.0--py311pl5321h9f068be_13'
        : 'quay.io/biocontainers/hhsuite:3.3.0--py311pl5321h9f068be_13'}"

    input:
    tuple val(meta), path(md5_file) // md5 table (column 1 domain file name, column 4 sequence)
    path db                         // folder with one or more TED-LH HH-suite databases (*_{a3m,cs219,hhm}.ff{data,index})

    output:
    tuple val(meta), path("*.hhr.gz"), emit: hhr
    tuple val("${task.process}"), val('hhsuite'), eval("hhblits -h | sed -n '1s/HHblits \\(.*\\):/\\1/p'"), emit: versions_hhsuite, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # TED-LH lite is one database, the full version is three (CATH classes 1 to 3): search all of them together
    databases=()
    while read -r cs219; do
        databases+=( -d "\${cs219%_cs219.ffdata}" )
    done < <(find -L ${db} -name '*_cs219.ffdata' | sort)
    if [ \${#databases[@]} -eq 0 ]; then
        echo "No TED-LH database (*_cs219.ffdata) found in ${db}" >&2
        exit 1
    fi

    # One FASTA file per domain from the md5 table
    mkdir queries
    awk -F '\\t' 'NR > 1 {
        id = \$1
        sub(/\\.pdb\$/, "", id)
        fasta = "queries/" id ".fasta"
        print ">" id "\\n" \$4 > fasta
        close(fasta)
    }' ${md5_file}

    # The reports are joined into one file, each starting with a "Query" line
    shopt -s nullglob
    for fasta in queries/*.fasta; do
        hhblits \\
            ${args} \\
            -cpu ${task.cpus} \\
            -i "\$fasta" \\
            "\${databases[@]}" \\
            -o report.hhr >&2
        cat report.hhr
    done | gzip -n > ${prefix}.hhr.gz
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo '' | gzip -n > ${prefix}.hhr.gz
    """
}
