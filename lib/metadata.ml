module Target = struct
  (* A target triple, such as "aarch64-apple-darwin". *)
  type t = string [@@deriving yojson]

  let unknown t = failwith (Printf.sprintf "Unknown target %S" t)

  let arch t =
    match String.split_on_char '-' t with
    | "aarch64" :: _ -> "ARM64"
    | "x86_64" :: _ -> "x86-64"
    | arch :: _ -> arch
    | [] -> unknown t
  ;;

  let os t =
    match String.split_on_char '-' t with
    | _ :: _ :: "darwin" :: _ -> "macOS"
    | _ :: _ :: "linux" :: _ -> "Linux"
    | _ :: _ :: "windows" :: _ -> "Windows"
    | _ -> unknown t
  ;;

  let to_human_readable_string t = Printf.sprintf "%s (%s)" (os t) (arch t)

  let to_description t =
    match os t, arch t with
    | "macOS", "ARM64" -> "macOS 14 or later for Apple silicon processors"
    | "macOS", _ -> "macOS 14 or later for Intel processors"
    | os, "ARM64" -> os ^ " for ARM 64-bit processors"
    | os, "x86-64" -> os ^ " for Intel and AMD 64-bit processors"
    | os, arch -> Printf.sprintf "%s for %s processors" os arch
  ;;
end

module Pdate = struct
  type t = Ptime.date

  let of_yojson json =
    json
    |> [%of_yojson: float]
    |> Result.map (fun f -> Ptime.of_float_s f |> Option.get |> Ptime.to_date)
  ;;

  let to_yojson pdate =
    Ptime.of_date pdate |> Option.get |> Ptime.to_float_s |> [%to_yojson: float]
  ;;
end

module Bundle = struct
  type t =
    { date : Pdate.t
    ; targets : Target.t list
    ; has_certificate : bool [@default false]
    ; commit : string [@default "-"]
    ; tag : string option [@default None]
    }
  [@@deriving yojson]

  let targets { targets; _ } = targets
  let commit { commit; _ } = commit
  let tag { tag; _ } = tag

  let matches_criteria ~tag ~target t =
    let t =
      match tag, t.tag with
      | None, None -> Some t
      | Some l, Some r when String.equal l r -> Some t
      | _, _ -> None
    in
    match t with
    | None -> false
    | Some t -> List.mem target t.targets
  ;;

  module Version = struct
    module Compare = struct
      module Syntax = struct
        let ( let+ ) comparison_result continue =
          match comparison_result with
          | 0 -> continue ()
          | non_equal -> non_equal
        ;;
      end
    end

    let parse tag = Scanf.sscanf_opt tag "%d.%d.%d" (fun x y z -> x, y, z)

    let compare (maj, min, patch) (maj', min', patch') =
      let open Compare.Syntax in
      let+ () = Int.compare maj maj' in
      let+ () = Int.compare min min' in
      Int.compare patch patch'
    ;;
  end

  module Option = struct
    include Option

    module Syntax = struct
      let ( let+ ) v f = map f v
      let ( let* ) = bind
    end
  end

  let bundle_with_tag bundle =
    let open Option.Syntax in
    let* tag = bundle.tag in
    let+ tag = Version.parse tag in
    tag, bundle
  ;;

  let max_bundle_by_version previous candidate =
    match previous with
    | None -> Some candidate
    | Some previous ->
      let previous_version, _ = previous in
      let candidate_version, _ = candidate in
      if Version.compare previous_version candidate_version < 0
      then Some candidate
      else Some previous
  ;;

  let newest_tagged bundles =
    bundles
    |> List.fold_left
         (fun acc bundle ->
            match bundle_with_tag bundle with
            | None -> acc
            | Some bundle_with_tag -> max_bundle_by_version acc bundle_with_tag)
         None
    |> Option.map snd
  ;;

  let get_date_string_from ?prefix t =
    let y, m, d = t.date in
    let date = Format.sprintf "%d-%02d-%02d" y m d in
    match prefix with
    | None -> date
    | Some prefix -> prefix ^ date
  ;;

  let ( / ) = Filename.concat
  let to_nightly_url ~base_url ~target ~date = base_url / date / target
  let to_stable_url ~base_url ~target ~tag = base_url / tag / target

  let to_certificate_url ~base_url ~target t =
    let date = get_date_string_from t in
    to_nightly_url ~base_url ~target ~date / "attestation.json"
  ;;

  let download_nightly_name ~date arch =
    (* TODO: why can the date be missing? *)
    match date with
    | None -> Format.sprintf "dune-%s.tar.gz" arch
    | Some date -> Format.sprintf "dune-%s-%s.tar.gz" date arch
  ;;

  let download_stable_name ~tag arch = Printf.sprintf "dune-%s-%s.tar.gz" tag arch

  let to_download_url ~base_url ~target t =
    let date = get_date_string_from t in
    match t.tag with
    | None ->
      to_nightly_url ~base_url ~target ~date
      / download_nightly_name ~date:(Some date) target
    | Some tag -> to_stable_url ~base_url ~target ~tag / download_stable_name ~tag target
  ;;

  let to_download_file target = download_nightly_name ~date:None target
end

type t = Bundle.t list [@@deriving yojson]

let latest_nightlies bundles =
  let nightlies =
    List.filter (fun bundle -> Option.is_none (Bundle.tag bundle)) bundles
  in
  List.fold_left
    (fun acc bundle ->
       let missing =
         List.filter
           (fun target -> not (List.mem_assoc target acc))
           (Bundle.targets bundle)
       in
       List.rev_append (List.map (fun target -> target, bundle) missing) acc)
    []
    nightlies
  |> List.rev
;;

let import_from_json file : t = Yojson.Safe.from_file file |> of_yojson |> Result.get_ok
