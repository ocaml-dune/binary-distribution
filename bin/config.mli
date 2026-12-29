module type Configuration = sig
  module Server : sig
    val url : string
  end

  module Path : sig
    val metadata : string
  end
end

module Production : Configuration
module Testing : Configuration
