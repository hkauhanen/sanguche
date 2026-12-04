using Distributed


@everywhere using Pkg
@everywhere Pkg.activate("Sanguche", io = devnull)
#@everywhere Pkg.instantiate()

@everywhere using ProgressMeter


try
    mkdir("../longresults")
catch e
end


# all processors need access to the following
@everywhere using CSV
@everywhere using DataFrames
@everywhere using FreqTables
@everywhere using Random
@everywhere using Serialization
@everywhere using Statistics
@everywhere using Pipe


# for a mysterious reason, we need to do the following to pass the 
# command-line argument to all worker processes; cf.
# https://discourse.julialang.org/t/how-to-pass-args-to-multiple-processes/80075/3
@everywhere myargfunc(x) = x
@everywhere dataset = myargfunc($ARGS)[1]


@everywhere grid = deserialize("../tmp/$dataset/dicts/grid.jls")
@everywhere Ddata = deserialize("../tmp/$dataset/dicts/Ddata.jls")
#@everywhere Ddists = deserialize("../tmp/$dataset/dicts/Ddists.jls")
@everywhere Djoins = deserialize("../tmp/$dataset/dicts/Djoins.jls")


# join counter function
@everywhere include("joinscores.jl")


@everywhere resultgrid = allcombinations(pair = unique(grid.pair),
                                         cap = [50, 100, 500],
                                         gravity_exponent = [0.0, 0.36, 0.52, 0.9, 1.0, 1.18, 2.0],
                                         gravity_type = ["km", "rank"],
                                         DataFrame)

results = @showprogress dt=1 desc="Computing..." @distributed (vcat) for r in eachrow(resultgrid)
    joinscores(r.pair, Ddata[r.pair], Djoins[r.pair]; cap = r.cap, gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type)
end


CSV.write("../longresults/newjoins_$dataset.csv", results)
