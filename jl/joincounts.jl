# get join counts for feature pair 'pair' in dataframe 'data'
# using distance table 'dist'
function joincounts(pair,
        data,
        dist;
        degree = 100,
        gravity_exponent = 1.0,
        gravity_type = "km")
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

