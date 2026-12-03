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
@everywhere using LinearAlgebra
@everywhere using MLBase
@everywhere using Random
@everywhere using Serialization
@everywhere using SkipNan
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


@everywhere resultgrid = allcombinations(
                                         cap = [50, 100],
                                         all_neighbours = ["no"],
                                         gravity_exponent = 0.0:0.05:1.0,
                                         gravity_type = ["km", "rank"],
                                         DataFrame
)

@everywhere function training(pair, df, joins; cap, gravity_exponent, gravity_type)
    jcounts = joinscores(pair, df, joins; cap = cap, gravity_exponent = gravity_exponent, gravity_type = gravity_type)

    pair_condensed = split(pair, " & ") |> prod

    jc11 = subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "11")).joinscore |> skipnan |> Statistics.mean
    jc12 = subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "12")).joinscore |> skipnan |> Statistics.mean
    jc21 = subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "21")).joinscore |> skipnan |> Statistics.mean
    jc22 = subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "22")).joinscore |> skipnan |> Statistics.mean

    overall_mean = Statistics.mean(skipnan([jc11, jc12, jc21, jc22]))

    if subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "11")).joinscore |> skipnan |> collect |> length == 0
        jc11 = overall_mean
    end

    if subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "12")).joinscore |> skipnan |> collect |> length == 0
        jc12 = overall_mean
    end

    if subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "21")).joinscore |> skipnan |> collect |> length == 0
        jc21 = overall_mean
    end

    if subset(jcounts, :ptype => (pt -> pt .== pair_condensed * "22")).joinscore |> skipnan |> collect |> length == 0
        jc22 = overall_mean
    end

    if isnan(jc11) && isnan(jc12) && isnan(jc21) && isnan(jc22)
        @warn println("A fully NaN join count vector encountered! :o")
    end

    mean_jcs = [jc11, jc12, jc21, jc22]

    return mean_jcs
end


@everywhere cosine_similarity(x::Vector{Float64}, y::Vector{Float64}) = LinearAlgebra.dot(x, y) / (LinearAlgebra.norm(x) * LinearAlgebra.norm(y))


@everywhere function evaluation(model, pair, df, joins; cap, gravity_exponent, gravity_type)
    mean_jcs = training(pair, df, joins; cap = cap, gravity_exponent = gravity_exponent, gravity_type = gravity_type)

    #error = (model .- mean_jcs) .^ 2 |> sum |> sqrt
    #error = abs.(1 .- model ./ mean_jcs) |> sum
    #error = dot(model, mean_jcs) / (norm(model) * norm(mean_jcs))
    simil = cosine_similarity(model, mean_jcs)

    return simil
end


results = @showprogress dt=1 desc="Computing..." @distributed (vcat) for r in eachrow(resultgrid)
    simils = Float64[]

    for pair in unique(grid.pair)
        # number of languages for this feature pair
        n = nrow(Ddata[pair])

        # xval scheme
        scheme = Kfold(n, 10)

        # cross-validate
        if r.all_neighbours == "yes"
            scores = MLBase.cross_validate(
                                           inds -> training(pair, Ddata[pair][inds, :], Djoins[pair]; cap = r.cap, gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type),
                                           (c, inds) -> evaluation(c, pair, Ddata[pair][inds, :], Djoins[pair]; cap = r.cap, gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type),
                                           n,           
                                           scheme
                                          )
        else
            scores = MLBase.cross_validate(
                                           inds -> training(pair, Ddata[pair][inds, :], subset(Djoins[pair], :neighbour_ID => (lid -> lid .∈ [Ddata[pair][inds, :].Language_ID])); cap = r.cap, gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type),
                                           (c, inds) -> evaluation(c, pair, Ddata[pair][inds, :], subset(Djoins[pair], :neighbour_ID => (lid -> lid .∈ [Ddata[pair][inds, :].Language_ID])); cap = r.cap, gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type),
                                           n,           
                                           scheme
                                          )
        end

        push!(simils, mean(scores))
    end

    DataFrame(gravity_exponent = r.gravity_exponent, gravity_type = r.gravity_type, cap = r.cap, all_neighbours = r.all_neighbours, accuracy = mean(simils))
end


CSV.write("../longresults/xval_$dataset.csv", results)
