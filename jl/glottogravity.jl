using Distributed

@everywhere using Pkg
@everywhere Pkg.activate("Sanguche"; io = devnull)

using ZipFile
using Random

Random.seed!(123)

@everywhere using CSV
@everywhere using DataFrames
@everywhere using Distributions
@everywhere using Pipe
@everywhere using StatsBase
@everywhere using ProgressMeter


# compute Glottolog distances, if not already computed
try
    mkdir("../tmp")
catch e
end

try
    mkdir("../tmp/glottolog")
catch e
end

if !isfile("../tmp/glottolog/glottolog-distances.csv")
    include("glottolog-distances.jl")
end


# parameters
@everywhere begin
    Nf = 500                   # number of focals to sample
    grexgen = 1.0             # gravity exponent for data generation
    erre = 1.0           # other generation parameter
    grex = 0.0:0.05:1.0        # gravity exponents to try in analysis
    caps = [50, 500]          # caps
    samplesizes = vcat(500:75:2000, 8312) # sample sizes
    maskprobs = 0.0:0.05:1.0
    reps = 1                # repetitions
end


# function to sample true neighbours
@everywhere function sampler(d::Float64; r = 1.0, s = 1.0)
    #StatsBase.sample(1:2, Weights([s * exp(-r*d), 1 - s * exp(-r*d)]))
    p = 1.0 / (1.0 + r*(d^s))
    StatsBase.sample([1, 0], Weights([p, 1-p]))
end


@everywhere function masker(spin; prob = 0.5)
    if spin == 0
        return rand() < prob ? 2 : 0
    else
        return spin
    end
end



# read in distances
#@everywhere alldists = CSV.read("../tmp/glottolog/glottolog-distances.csv", DataFrame)

@everywhere outerdists = subset(alldists, :rank => (r -> r .<= 500))

# language IDs
@everywhere languages = unique(outerdists.language_ID)

# sample "true" neighbours
@everywhere transform!(outerdists, :distance => ByRow(d -> sampler.(d; r = erre, s = grexgen)) => :spin)

# distance offset (in case a neighbour is at zero kilometres distance,
# we have a divide by zero problem in the gravity model; increase all
# distances by one kilometre to avoid this)
@everywhere doffset = 1.0

#@everywhere transform!(outerdists, :spin => ByRow(s -> masker.(s; prob = 0.5)) => :spin)



# focals
@everywhere focals = StatsBase.sample(languages, Nf; replace = false)

# results frame
@everywhere outframe = allcombinations(DataFrame, focal = focals, maskprob = maskprobs)

#results = @distributed (vcat) for outerrow in eachrow(outframe)
results = @showprogress dt=1 desc="Computing..." @distributed (vcat) for outerrow in eachrow(outframe)
    focal = outerrow.focal

    dists = subset(outerdists, :language_ID => (lid -> lid .== focal))

    transform!(dists, :spin => ByRow(s -> masker.(s; prob = outerrow.maskprob)) => :spin)

    # number of true neighbours
    K_true = @pipe subset(dists, :language_ID => (lid -> lid .== focal)) |> subset(_, :spin => (s -> s .== 1)) |> nrow
    total = subset(dists, :language_ID => (lid -> lid .== focal)) |> nrow
    K_true_prop = K_true / total

    # number of false neighbours
    K_false = @pipe subset(dists, :language_ID => (lid -> lid .== focal)) |> subset(_, :spin => (s -> s .== 2)) |> nrow
    K_false_prop = K_false / total

    frame = allcombinations(DataFrame, grex = grex, cap = caps, n = samplesizes, rep = 1)

    out = DataFrame()

    for r in eachrow(frame)
        # take a sample of the population
        sampledlangs = StatsBase.sample(languages, r.n; replace = false)

        # estimate number of true neighbours from this sample, for current
        # gravity exponent and cap
        K_est = 0.0
        K_est_prop = 0.0
        N_nei = 0

        try
            sampledata = @pipe subset(dists, :language_ID => (lid -> lid .== focal)) |> subset(_, :neighbour_ID => (nid -> nid .∈ [sampledlangs])) #|> deepcopy

            sampledata.samplerank = 1:nrow(sampledata)

            #K_est = @pipe subset(sampledata, :samplerank => (sr -> sr .<= r.cap)) |> subset(_, :spin => (s -> s .== 1)) |> sum(1 ./ (doffset .+ 0.1 .* (_.distance .^ r.grex)))
            K_est = @pipe subset(sampledata, :samplerank => (sr -> sr .<= r.cap)) |> subset(_, :spin => (s -> s .> 0)) |> sum(1 ./ (1.0 .* (doffset .+ _.distance) .^ r.grex))
            total = subset(sampledata, :samplerank => (sr -> sr .<= r.cap)) |> nrow
            K_est_prop = K_est / total

            N_nei = @pipe subset(sampledata, :samplerank => (sr -> sr .<= r.cap)) |> nrow
        catch e
        end

        #println(K_true)
        #println(K_est)

        df = DataFrame(focal = focal, maskprob = outerrow.maskprob, grex = r.grex, cap = r.cap, n = r.n, rep = r.rep, K_true = K_true, K_false = K_false, K_est = K_est, K_true_prop = K_true_prop, K_false_prop = K_false_prop, K_est_prop = K_est_prop, N_nei = N_nei, error = K_est - K_true, error_prop = K_est_prop - K_true_prop)

        out = vcat(out, df)
    end

    out
end


#=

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



function masker(spin; prob = 0.5)
return rand() < prob ? 1 : spin
end


function experiment(distances, n, grex, degree, maskprob)
dists = deepcopy(distances)

transform!(dists, :spin => (s -> masker.(s; prob = maskprob)) => :spin)

sample = dists[StatsBase.sample(1:nrow(dists), n; replace = false), :]

sort!(sample, :distance)

sample = sample[1:degree, :]

subset!(sample, :spin => (s -> s .== 1))

return sample.distance .^ -grex |> sum
end


actual = experiment(distances, nrow(distances), 0.0, 50, 0.0)



frame = allcombinations(DataFrame, 
degree = 50,
n = [300, 1000, 3000],
gravity_exponent = 0.0:0.005:0.4,
maskprob = 0.1,
joins = -1.0)

reps = 1000

for r in eachrow(frame)
surrogates = [experiment(distances, r.n, r.gravity_exponent, r.degree, r.maskprob) for i in 1:reps] |> mean
r.joins = abs(actual - surrogates)
end


using StatsPlots

@df frame plot(:gravity_exponent, :joins, group = :n, layout = (1,3), title = ["n = 300" "n = 1000" "n = 3000"], legend = false, size = (1000, 300), margin = 0.5 * Plots.cm); xlabel!("gravity exponent"); ylabel!("absolute difference in joins")

savefig("../output/grex.pdf")


=#
