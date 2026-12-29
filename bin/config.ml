module type Configuration = sig
  module Server : sig
    val url : string
  end

  module Path : sig
    val metadata : string
  end
end

module Production : Configuration = struct
  module Server = struct
    let url = "https://get.dune.build/"
  end

  module Path = struct
    let metadata = "./metadata.json"
  end
end

module Testing : Configuration = struct
  module Server = struct
    let url = "https://get.dune.build/test"
  end

  module Path = struct
    let metadata = "./metadata.json"
  end
end
