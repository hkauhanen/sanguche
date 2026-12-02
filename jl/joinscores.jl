# get join scores for feature pair 'pair' in dataframe 'data'
# using joins table 'joins'
function joinscores(pair::String,
        data::DataFrame,
        joins::DataFrame;
        cap = 500,
        gravity_exponent = 1.0,
        gravity_type = "km")
    sjoins = subset(joins, :eachindex => (ei -> ei .<= cap))

    sjoins.distance = ifelse.(sjoins.distance .== 0.0, 1.0, sjoins.distance)

    if gravity_type == "km"
        transform!(sjoins, [:distance, :ORjoin] => ((d, oj) -> oj .* d .^ -gravity_exponent) => :weight)
    elseif gravity_type == "rank"
        transform!(sjoins, [:eachindex, :ORjoin] => ((d, oj) -> oj .* d .^ -gravity_exponent) => :weight)
    else
        error("Invalid gravity_type!")
    end

    out = @pipe sjoins |> groupby(_, :language_ID) |> combine(_, :weight => sum => :joinscore)

    formatted = innerjoin(data, out, on = :Language_ID => :language_ID)

    formatted.pair .= pair
    formatted.ptype = prod(split(pair, " & ")) .* formatted.type

    formatted.N .= nrow(data)

    formatted.cap .= cap
    formatted.gravity_exponent .= gravity_exponent
    formatted.gravity_type .= gravity_type

    return select(formatted, [:pair, :class, :status, :N, :type, :ptype, :attestation, :pedigree, :Language_ID, :Family, :cap, :gravity_exponent, :gravity_type, :frequency, :joinscore])
end

#=


#data = deepcopy(Ddata[pair])
#data = deepcopy(df)
#data = df
#dist = Ddists[pair]

dist.distance .= ifelse.(dist.distance .== 0, 10, dist.distance)

gridhere = subset(grid, :pair => (p -> p .== pair))

data.pair .= pair
data.degree .= degree
data.gravity_exponent .= gravity_exponent
data.gravity_type .= gravity_type

data.joincount .= -1.0

data.min_distance .= -1.0
data.mean_distance .= -1.0
data.max_distance .= -1.0

for r in eachrow(data)
lang = r.Language_ID
focal = r.type

f1 = focal[1]
f2 = focal[2]

f1joins = f1 .* ["1", "2"]
f2joins = ["1", "2"] .* f2
ORjoins = union(f1joins, f2joins)

distances = subset(dist, :language_ID => (lid -> lid .== lang))

subset!(distances, :eachindex => (id -> id .<= degree))

neighbours = distances.neighbour_ID

neighbours_data = subset(data, :Language_ID => (lid -> lid .∈ [neighbours]))

neighbours_of_relevant_type = subset(neighbours_data, :type => (typ -> typ .∈ [ORjoins])).Language_ID

# distances to relevant_neighbours
drn = subset(distances, :neighbour_ID => (nid -> nid .∈ [neighbours_of_relevant_type]))

if nrow(drn) > 0
r.min_distance = minimum(drn.distance)
r.mean_distance = Statistics.mean(drn.distance)
r.max_distance = maximum(drn.distance)

if gravity_type == "km"
joincount = sum(drn.distance .^ -gravity_exponent)
elseif gravity_type == "rank"
joincount = sum(drn.eachindex .^ -gravity_exponent)
end

r.joincount = joincount
else
r.min_distance = NaN
r.mean_distance = NaN
r.max_distance = NaN
r.joincount = NaN
end

end

transform!(data, :pair => (p -> Tuple.(split.(p, " & "))) => [:f1, :f2])
data.ptype .= data.f1 .* data.f2 .* data.type

data.N .= nrow(data)

return data[:, [:pair, :class, :status, :N, :type, :ptype, :attestation, :pedigree, :Language_ID, :Family, :degree, :gravity_exponent, :gravity_type, :min_distance, :mean_distance, :max_distance, :frequency, :joincount]]
end


=#
