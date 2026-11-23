using Pkg
Pkg.activate("Sanguche")

using DataFrames
using Distributions
using Pipe
using StatsBase

import Random
#Random.seed!(123)


# total number of languages ("population size")
N = 7000


# scatter languages at random
x = vcat(0.5, rand(N))
y = vcat(0.5, rand(N))
data = DataFrame(x=x, y=y)
data.id = "lang" .* string.(1:nrow(data))

distances = crossjoin(DataFrame(data[1,:]), data, makeunique = true)
rename!(distances, [:x, :y, :id, :nei_x, :nei_y, :nei_id])
subset!(distances, [:id, :nei_id] => ((a,b) -> a .!= b))

distances.distance .= @pipe (distances.x .- distances.nei_x) .^ 2 .+ (distances.y .- distances.nei_y) .^ 2 |> sqrt.(_)

function sampler(d; s = 1.0, r = 10.0)
    #StatsBase.sample(1:2, Weights([s * exp(-r*d), 1 - s * exp(-r*d)]))
    StatsBase.sample(1:2, Weights([1/(1 + r*d), 1 - 1/(1 + r*d)]))
end

transform!(distances, :distance => (d -> sampler.(d)) => :spin)


function experiment(distances, n, grex, degree)
    sample = distances[StatsBase.sample(1:nrow(distances), n; replace = false), :]

    sort!(sample, :distance)

    sample = sample[1:degree, :]

    subset!(sample, :spin => (s -> s .== 1))

    return sample.distance .^ -grex |> sum
end


actual = experiment(distances, nrow(distances), 0.0, 50)


frame = allcombinations(DataFrame, 
                        degree = 50,
                        n = [300, 1000, 3000],
                        gravity_exponent = 0.0:0.005:0.4,
                        joins = -1.0)

reps = 1000

for r in eachrow(frame)
    surrogates = [experiment(distances, r.n, r.gravity_exponent, r.degree) for i in 1:reps] |> mean
    r.joins = abs(actual - surrogates)
end


using StatsPlots

@df frame plot(:gravity_exponent, :joins, group = :n, layout = (1,3), title = ["n = 300" "n = 1000" "n = 3000"], legend = false, size = (1000, 300), margin = 0.5 * Plots.cm); xlabel!("gravity exponent"); ylabel!("absolute difference in joins")

savefig("../output/grex.pdf")



