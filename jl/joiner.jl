using Pkg
Pkg.activate("Sanguche", io = devnull)


using DataFrames
using Pipe
using Serialization
using ProgressMeter


dataset = ARGS[1]


grid = deserialize("../tmp/$dataset/dicts/grid.jls")
Ddata = deserialize("../tmp/$dataset/dicts/Ddata.jls")
Ddists = deserialize("../tmp/$dataset/dicts/Ddists.jls")

Djoins = Dict()


function isORjoin(focal::String, neigh::String)
    f1 = focal[1]
    f2 = focal[2]

    f1joins = ["$(f1)1", "$(f1)2"]
    f2joins = ["1$(f2)", "2$(f2)"]

    ORjoins = union(f1joins, f2joins)

    if neigh ∈ ORjoins
        return 1
    else
        return 0
    end
end


@showprogress dt=1 desc="Processing..." for k in keys(Ddists)
    val = Ddists[k]

    datahere = Ddata[k]

    rename!(datahere, [:language_ID, :Family, :f1, :f2, :language_type, :frequency, :class, :attestation, :status, :pedigree])

    tmp = innerjoin(val, datahere; on = :language_ID)
    
    select!(datahere, [:language_ID, :language_type])

    rename!(datahere, [:neighbour_ID, :neighbour_type])

    tmp2 = innerjoin(tmp, datahere; on = :neighbour_ID)

    transform!(tmp2, [:language_type, :neighbour_type] => ((f, n) -> isORjoin.(f, n)) => :ORjoin)

    Djoins[k] = tmp2
end


serialize("../tmp/$dataset/dicts/Djoins.jls", Djoins)
