# Makes the dataframe that collects all our results, each row representing
# one unique combination of features. Additionally adds summary statistics
# such as (plain) phi coefficients and type frequencies.
#


using Pkg
Pkg.activate("Sanguche"; io = devnull)

println("Preparing dictionaries...")


using CodecZlib
using Combinatorics
using CSV
using DataFrames
using FreqTables
using HypothesisTests
using Statistics
using Serialization
using StatsBase
using Distributions
using ProgressMeter


dataset = ARGS[1]

include("features_$dataset.jl")
include("params.jl")


NEIGHLIMIT = 500


# alpha is defined in params.jl
dispref_alpha = alpha
pref_alpha = alpha


try
    mkdir("../tmp")
catch e
end


try
    mkdir("../tmp/$dataset")
catch e
end


folder = "../tmp/$dataset"


try
    mkdir("$folder/dicts")
catch e
end


pairs = combinations(features_pretty, 2)

results = DataFrame(pair=[v[1] * " & " * v[2] for v in pairs],
                    f1=[v[1] for v in pairs], 
                    f2=[v[2] for v in pairs])


# If one of the features in the pair is in 'control_features', the pair is a control.
# Else, it is a target pair.
f1s = [f in control_features for f in results[:, :f1]]
f2s = [f in control_features for f in results[:, :f2]]
results.class = ifelse.(f1s .+ f2s .> 0, "control", "target")



data = CSV.read("$folder/data.csv", DataFrame)


# function to calculate phi coefficient for a matrix/contingency table
function phi_coefficient(x)
  (x[1,1]*x[2,2] - x[1,2]*x[2,1])/sqrt(sum(x[1,:])*sum(x[2,:])*sum(x[:,1])*sum(x[:,2]))
end


# we now add a number of summary statistics:
# - phi coefficient
# - p-value from Fisher's exact test for the above
# - frequencies of types for each feature pair
# - information about preferred/dispreferred status

results.phi .= 0.0
results.phi_pvalue .= 0.0
results.freq11 .= 0.0
results.freq12 .= 0.0
results.freq21 .= 0.0
results.freq22 .= 0.0

results.absfreq11 .= 0
results.absfreq12 .= 0
results.absfreq21 .= 0
results.absfreq22 .= 0

results.pref11 .= 0
results.pref12 .= 0
results.pref21 .= 0
results.pref22 .= 0

results.dispref11 .= 0
results.dispref12 .= 0
results.dispref21 .= 0
results.dispref22 .= 0

results.pref11_pval .= 1.0
results.pref12_pval .= 1.0
results.pref21_pval .= 1.0
results.pref22_pval .= 1.0

results.dispref11_pval .= 1.0
results.dispref12_pval .= 1.0
results.dispref21_pval .= 1.0
results.dispref22_pval .= 1.0


@showprogress dt=1 desc="Processing types..." for r in 1:nrow(results)
  # contingency table for features on row 'r' of results table
  cont = freqtable(data[:, results[r, :f1]], data[:, results[r, :f2]], skipmissing=true)

  # phi coefficient
  results[r, :phi] = phi_coefficient(cont)

  # p-value from Fisher's exact test
  results[r, :phi_pvalue] = pvalue(FisherExactTest(Matrix(cont)...))

  # add type frequencies and preference status
  for x in 1:2
    for y in 1:2
        # make a copy of contingency table
        conthere = copy(cont)

      # frequency of this type
      results[r, "freq" * string(x) * string(y)] = prop(conthere)[x,y]
      results[r, "absfreq" * string(x) * string(y)] = conthere[x,y]

      # number of languages with feature 1 == "off"
      local Ni = sum(conthere[x,:])

      # number of languages with feature 2 == "off"
      local Nj = sum(conthere[:,y])

      # number of languages with off-off
      local X = conthere[x,y]
      
      # total number of languages in contingency table
      local N = sum(conthere)

      # probability of less than X languages in off-off state
      dis = Distributions.Hypergeometric(Ni, N - Ni, Nj)
      local pval = sum([Distributions.pdf(dis, y) for y in 0:X])

      # probability of more than X languages in off-off state
      local pval2 = sum([Distributions.pdf(dis, y) for y in X:N])

      results[r, "dispref" * string(x) * string(y) * "_pval"] = pval
      results[r, "pref" * string(x) * string(y) * "_pval"] = pval2

      if pval < dispref_alpha
          results[r, "dispref" * string(x) * string(y)] = 1
      end
      if pval2 < pref_alpha
          results[r, "pref" * string(x) * string(y)] = 1
      end
    end
  end
end


jawa = CSV.read("../tmp/gbwals_all_pairs.csv", DataFrame)

subset!(jawa, :dataset => (ds -> lowercase.(ds) .== dataset))

transform!(jawa, [:feat1, :feat2] => ByRow(((a,b) -> "$a-$b")) => :fpair) 
transform!(jawa, :fpair => (fp -> Set.(split.(fp, "-"))) => :pair_ID)

transform!(results, :pair => (p -> Set.(split.(p, " & "))) => :pair_ID)

LBFLEVEL = 4.0

grid = outerjoin(results, jawa, on = :pair_ID)

# assume control pairs are non-interacting by fiat
grid.lbf = ifelse.(ismissing.(grid.lbf), -100.0, grid.lbf)

grid.status = ifelse.(grid.lbf .>= LBFLEVEL, "interacting", "non-interacting")

results = grid


if !isfile("$folder/dicts/dists.csv.gz")
    println("Downloading distance files...")
  if dataset == "wals"
    download("https://raw.githubusercontent.com/hkauhanen/wals-distances/master/wals-distances.csv.gz", "$folder/dicts/dists.csv.gz")
  elseif dataset == "grambank"
    #download("https://raw.githubusercontent.com/hkauhanen/grambank-distances/main/grambank-distances-under5000km.csv", "./dicts/dists.csv.gz")
    #cp("/home/hkauhanen/Work/grambank-distances-random/grambank-distances-under5000km.csv", "./dicts/dists.csv")
    download("https://raw.githubusercontent.com/hkauhanen/grambank-distances/main/grambank-distances.csv.gz", "$folder/dicts/dists.csv.gz")
  end
end

dists = CSV.read("$folder/dicts/dists.csv.gz", DataFrame)

Ddata = Dict()
Ddists = Dict()

@showprogress dt=1 desc="Preparing dictionaries..." for r in eachrow(results)
  local tmp = data[:, ["Language_ID", "Family", r.f1, r.f2]]
  dropmissing!(tmp)
  transform!(tmp, [r.f1, r.f2] => ((a,b) -> string.(a) .* string.(b)) => :type)

  local tmp2 = subset(dists, :language_ID => (a -> a .∈ [tmp.Language_ID]))
  tmp2 = subset(tmp2, :neighbour_ID => (a -> a .∈ [tmp.Language_ID]))

  tmp = subset(tmp, :Language_ID => (a -> a .∈ [tmp2.language_ID]))

  tmp2 = combine(groupby(tmp2, :language_ID), :neighbour_ID, :distance, eachindex)
  
  subset!(tmp2, :eachindex => i -> i .<= NEIGHLIMIT)

  Ddata[r.pair] = tmp
  Ddists[r.pair] = tmp2
end


@showprogress dt=1 desc="Attestation and status..." for pair in keys(Ddata)
    gridhere = subset(results, :pair => (p -> p .== pair))

    val = Ddata[pair]

    val.frequency .= -1.0
    val.class .= ""
    val.attestation .= ""
    val.status .= gridhere.status
    val.pedigree .= ""

    for r in eachrow(val)
        focal = r.type

        r.frequency = gridhere[!, "freq" * focal][1]
        r.class = gridhere.class[1]


        if gridhere[!, "pref" * focal][1] == 1
            r.attestation = "overattested"
        elseif gridhere[!, "dispref" * focal][1] == 1
            r.attestation = "underattested"
        else
            r.attestation = "NA"
        end

        if r.status == "interacting" && r.attestation == "underattested"
            r.pedigree = "dispreferred"
        elseif r.class == "control" && r.attestation == "underattested"
            r.pedigree = "control under"
        elseif r.status == "interacting" && r.attestation == "overattested"
            r.pedigree = "preferred"
        elseif r.class == "control" && r.attestation == "overattested"
            r.pedigree = "control over"
        else
            r.pedigree = "other"
        end
    end
end


println("Serializing...")

serialize("$folder/dicts/grid.jls", results)
serialize("$folder/dicts/Ddata.jls", Ddata)
serialize("$folder/dicts/Ddists.jls", Ddists)


println("Done! Output written to $folder/dicts.")



