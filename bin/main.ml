open Sandworm
open Cmdliner

module Common_args = struct
  let testing =
    let doc = "Run in test configuration." in
    Arg.(value & flag & info ~doc [ "testing" ])
  ;;

  let dev =
    let doc = "Active development features" in
    Arg.(value & flag & info ~doc [ "dev" ])
  ;;

  let port =
    let doc = "Specify a port for the web server" in
    Arg.(value & opt int 8080 & info ~doc [ "p"; "port" ])
  ;;
end

module Http = struct
  let serve dev (module Config : Config.Configuration) port =
    let title = "Dune Nightly" in
    let base_url = Config.Server.url in
    let bundles = Metadata.import_from_json Config.Path.metadata in
    let latest_release =
      match Metadata.Bundle.newest_tagged bundles with
      | None -> "<RELEASE>"
      | Some bundle ->
        (* guaranteed to exist at this point *)
        bundle |> Metadata.Bundle.tag |> Option.get
    in
    let routes =
      let main_page = Web.generate_main_page ~title ~base_url ~latest_release bundles in
      Web.Route.empty
      |> Web.Route.add ~path:"/" main_page
      |> Web.Route.add ~path:"/index.html" main_page
    in
    Server.serve ~dev ~base_url routes port bundles
  ;;

  let term =
    let open Term.Syntax in
    let+ dev = Common_args.dev
    and+ testing = Common_args.testing
    and+ port = Common_args.port in
    let config =
      match testing with
      | false -> (module Config.Production : Config.Configuration)
      | true -> (module Config.Testing)
    in
    serve dev config port
  ;;

  let info =
    let doc = "Run the HTTP server and expose the content on a specific port." in
    Cmd.info "serve" ~doc
  ;;

  let cmd = Cmd.v info term
end

let info = Cmd.info "sandworm"
let root_term = Term.ret (Term.const (`Help (`Pager, None)))

let () =
  let cmd = Cmd.group ~default:root_term info [ Http.cmd ] in
  Cmd.eval cmd |> exit
;;
