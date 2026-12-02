# Computes great-circle distances between every pair of languages in
# Glottolog (for which latitudes and longitudes exist).
#
# Based on an earlier script for the equivalent procedure in Grambank,
# https://github.com/hkauhanen/grambank-distances.
#
# Assumes a spherical Earth of radius 6,371 km.
#
#
# - Henri Kauhanen 2024–2026


println("Preparing...")

using Pkg
Pkg.activate("Sanguche"; io = devnull)
Pkg.instantiate()


using CodecZlib
using CSV
using DataFrames
using ProgressMeter
using ZipFile


# computes great-circle distance between (phi1, lambda1) and (phi2, lambda2)
function greatcircle(phi1::Float64, lambda1::Float64, phi2::Float64, lambda2::Float64)
    return 2 .* 6_371 .* asin.(sqrt.(0.5 .* (1 .- cos.(phi2 .- phi1) .+ cos.(phi1) .* cos.(phi2) .* (1 .- cos.(lambda2 .- lambda1)))))
end


# computes distances between all pairs of languages in dataframe 'languages'
function compute_distances(languages::DataFrame)
    # select only columns we need
    languages = select(languages, :id, :latitude, :longitude)
    rename!(languages, [:ID, :Latitude, :Longitude])

    # some languages are missing latitudes and longitudes
    languages = dropmissing(languages)

    # cross join
    languages = crossjoin(languages, languages, makeunique=true)

    # remove self-pairs
    subset!(languages, [:ID, :ID_1] => (a,b) -> a .!= b)

    # group by language ID
    languages = groupby(languages, :ID)

    @showprogress dt=1 desc="Computing distances..." for df in languages
        # compute distance
        transform!(df, [:Latitude, :Longitude, :Latitude_1, :Longitude_1] => ((a,b,c,d) -> greatcircle.(deg2rad.(a), deg2rad.(b), deg2rad.(c), deg2rad.(d))) => :distance)

        # sort by increasing distance
        sort!(df, :distance)
    end

    # collect results, adding rank column
    languages = transform(languages, eachindex => :rank)

    languages = select(languages, :ID, :ID_1, :distance, :rank)

    rename!(languages, [:language_ID, :neighbour_ID, :distance, :rank])

    return languages
end


# temporary file to hold language data
langfile = tempname()


# obtain Glottolog language data
tmpfile = tempname()
gb = download(
              "https://zenodo.org/records/24104033/files/glottolog_languoid.csv.zip?download=1",
              tmpfile
             )

# open zipfile
r = ZipFile.Reader(tmpfile)

# get index of language data file inside zipfile
i = findfirst(occursin.("languoid.csv", [f.name for f in r.files]))

# write out
write(langfile, read(r.files[i], String))

# read CSV and take languages only, and only languages with
# latitudes and longitudes
langs = CSV.read(langfile, DataFrame)
subset!(langs, :level => (lev -> lev .== "language"))
dropmissing!(langs, :latitude)
dropmissing!(langs, :longitude)

# compute distances
distances = compute_distances(langs)


# write results
println("Writing output (please be patient, there are almost 3 GB to write)...")
CSV.write("../tmp/glottolog/glottolog-distances.csv", distances, compress=false)

