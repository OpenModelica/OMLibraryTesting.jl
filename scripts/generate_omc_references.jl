#=
Author: John Tinnerholm
omc's reference results for a library version without reference results of its own, into this repository:
`reference/OMC/<Name>_<version>/<key>.csv.xz` (`omc_reference_dir`), what `reference_source` falls back to.

For each model of models/experiments_<Name>_<version>.txt omc simulates the experiment (its start and stop time)
at tolerance min(the experiment's, 1e-8) with 500 intervals, and keeps the states: classType rSta in
<model>_init.xml, without omc's `$` variables, protected and hideResult ones (not in the result file) and the
ones constant in the result (not trajectories; filterSimulationResults refuses them for CSV). A model without
states keeps its algebraic variables (rAlg), at most 200. filterSimulationResults writes the CSV, 7-Zip
compresses it. A model whose file exists is skipped.

Usage:
    julia --project=. scripts/generate_omc_references.jl <omc> <Name_version> [ntasks = 4] [timeout = 600]

It prints a line per model: the model, its status (states, algebraic, exists, omc failed, no signals,
filter failed, timeout), the number of signals and the seconds.
=#

using OMLibraryTesting
import p7zip_jll

const OLT = OMLibraryTesting

"""
    init_variables(init_xml, class_type) -> Vector{String}

The names of the variables of `class_type` (`"rSta"`, `"rAlg"`) in an omc `_init.xml` that its result file
keeps: not protected, not hideResult, not omc's own (`\$...`).
"""
function init_variables(init_xml::String, class_type::String)::Vector{String}
    local names::Vector{String} = String[]
    for block in Iterators.drop(eachsplit(read(init_xml, String), "<ScalarVariable"), 1)
        local name = match(r"name = \"([^\"]*)\"", block)
        local kind = match(r"classType = \"([^\"]*)\"", block)
        (name === nothing || kind === nothing || kind[1] != class_type) && continue
        occursin(r"isProtected = \"true\"|hideResult = \"true\"", block) && continue
        startswith(name[1], "\$") && continue
        push!(names, replace(String(name[1]), "&quot;" => "\"", "&amp;" => "&"))
    end
    return names
end

"""
    trajectory_names(mat) -> Set{String}

The names of the variables an omc result file (MAT v4, binTrans) keeps over time: dataInfo's first row 2.
"""
function trajectory_names(mat::String)::Set{String}
    local f::OLT.MatV4File = OLT.read_matv4(mat)
    local names::Matrix{UInt8} = f.text["name"]
    local info::Matrix{Float64} = f.numeric["dataInfo"]
    return Set{String}(OLT._mat_string(names[:, j]) for j in axes(names, 2) if Int(info[1, j]) == 2)
end

"""
    mos_string(s) -> String

`s` as a string literal of a .mos script.
"""
mos_string(s::String)::String = "\"" * replace(s, "\\" => "\\\\", "\"" => "\\\"") * "\""

"""
    run_omc(omc, mos, dir, timeout) -> Tuple{Bool, String}

omc on the script `mos` in `dir`, killed after `timeout` seconds: whether it finished, and its output.
"""
function run_omc(omc::String, mos::String, dir::String, timeout::Float64)::Tuple{Bool, String}
    local log::String = joinpath(dir, mos * ".log")
    local p::Base.Process = run(pipeline(Cmd(`$omc $mos`; dir = dir); stdout = log, stderr = log); wait = false)
    local timedOut::Base.RefValue{Bool} = Ref(false)
    local timer::Timer = Timer(timeout) do _
        process_running(p) && (timedOut[] = true; kill(p))
    end
    wait(p)
    close(timer)
    return (!timedOut[], isfile(log) ? read(log, String) : "")
end

"""
    generate(model, tolerance, omc, name, version, out_dir, timeout) -> Tuple{String, Int}

The reference of one model in `out_dir/<key>.csv.xz`: its status and number of signals.
"""
function generate(model::String, tolerance::Float64, omc::String, name::String, version::String, out_dir::String,
                  timeout::Float64)::Tuple{String, Int}
    local dest::String = joinpath(out_dir, OLT._model_name_to_ref_key(model) * ".csv.xz")
    isfile(dest) && return ("exists", 0)
    return mktempdir() do work::String
        local tol::Float64 = tolerance > 0 ? min(tolerance, 1e-8) : 1e-8
        write(joinpath(work, "sim.mos"),
              "loadModel($name, {$(mos_string(version))}); getErrorString();\n" *
              "res := simulate($model, tolerance=$tol, numberOfIntervals=500, outputFormat=\"mat\"); getErrorString();\n")
        local (finished::Bool, out::String) = run_omc(omc, "sim.mos", work, timeout)
        finished || return ("timeout", 0)
        local result::String = joinpath(work, model * "_res.mat")
        local init::String = joinpath(work, model * "_init.xml")
        (isfile(result) && isfile(init) && !occursin("Simulation execution failed", out)) || return ("omc failed", 0)
        local traj::Set{String} = trajectory_names(result)
        local kind::String = "states"
        local signals::Vector{String} = filter(in(traj), init_variables(init, "rSta"))
        if isempty(signals)
            kind = "algebraic"
            signals = first(filter(in(traj), init_variables(init, "rAlg")), 200)
        end
        isempty(signals) && return ("no signals", 0)
        write(joinpath(work, "filter.mos"),
              "filterSimulationResults($(mos_string(result)), \"ref.csv\", vars={$(join(mos_string.(signals), ", "))}); getErrorString();\n")
        run_omc(omc, "filter.mos", work, timeout)
        local csv::String = joinpath(work, "ref.csv")
        isfile(csv) || return ("filter failed", 0)
        local xz::String = joinpath(work, "ref.csv.xz")
        run(pipeline(`$(p7zip_jll.p7zip()) a -txz -mx=9 $xz $csv`; stdout = devnull))
        mkpath(out_dir)
        mv(xz, dest; force = true)
        return (kind, length(signals))
    end
end

"""
    main(args)

`generate` for each experiment model of a library version, `ntasks` omc processes at a time.
"""
function main(args::Vector{String})::Nothing
    length(args) >= 2 || error("usage: generate_omc_references.jl <omc> <Name_version> [ntasks] [timeout]")
    local omc::String = args[1]
    local lib::String = args[2]
    local ntasks::Int = length(args) > 2 ? parse(Int, args[3]) : 4
    local timeout::Float64 = length(args) > 3 ? parse(Float64, args[4]) : 600.0
    local (name::String, version::String) = String.(rsplit(lib, '_'; limit = 2))
    local out_dir::String = OLT.omc_reference_dir(name, version)
    local entries::Vector{Tuple{String, Float64}} = Tuple{String, Float64}[]
    for line in eachline(joinpath(@__DIR__, "..", "models", "experiments_$lib.txt"))
        local parts::Vector{SubString{String}} = split(strip(line), '|')
        (isempty(parts) || isempty(parts[1])) && continue
        push!(entries, (String(parts[1]), length(parts) > 2 && !isempty(parts[3]) ? parse(Float64, parts[3]) : 1e-6))
    end
    local t0::Float64 = time()
    asyncmap(entries; ntasks = ntasks) do (model, tolerance)
        local t::Float64 = time()
        local (status::String, n::Int) = generate(model, tolerance, omc, name, version, out_dir, timeout)
        println("$model\t$status\t$n\t$(round(time() - t; digits = 1))")
        flush(stdout)
    end
    println(stderr, "$lib: $(length(entries)) models in $(round(Int, time() - t0)) s, $out_dir")
    return nothing
end

main(ARGS)
