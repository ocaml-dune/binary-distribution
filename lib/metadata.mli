module Target : sig
  type t = string

  val arch : t -> string
  val os : t -> string
  val to_human_readable_string : t -> string
  val to_description : t -> string
end

module Bundle : sig
  type t

  val targets : t -> Target.t list
  val commit : t -> string
  val tag : t -> string option
  val to_download_file : Target.t -> string
  val to_download_url : base_url:string -> target:Target.t -> t -> string
  val to_certificate_url : base_url:string -> target:Target.t -> t -> string
  val get_date_string_from : ?prefix:string -> t -> string

  (* returns [true] if the bundle matches the query *)
  val matches_criteria : tag:string option -> target:Target.t -> t -> bool

  (* returns the bundle with the highest version number *)
  val newest_tagged : t list -> t option
end

(* [import_from_json filename] reads the file and parses it into a list of [Bundle.t] *)
val import_from_json : string -> Bundle.t list

(* The newest nightly bundle of each target. Those of the newest bundle come first.
   Expects the newest bundles first. *)
val latest_nightlies : Bundle.t list -> (Target.t * Bundle.t) list
