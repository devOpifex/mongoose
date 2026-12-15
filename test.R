pkgload::load_all(quiet = TRUE)

mirai::daemons(4L)

routes <- Routes() |>
  get("/slow", \(req) {
    mirai::mirai({
      Sys.sleep(5L)
      mongoose::Response("5 seconds")
    })
  }) |>
  get("/quick", \(req) Response("Instant")) |>
  get("/hello", \(req) Response("Hello from R!")) |>
  post("/echo", \(req) Response(req$body)) |>
  # html form (htmltools) that posts multipart/form-data to /multipart
  get("/form", \(req) {
    page <- htmltools::tags$html(
      htmltools::tags$body(
        htmltools::tags$h1("Upload"),
        htmltools::tags$form(
          action = "/multipart",
          method = "post",
          enctype = "multipart/form-data",
          htmltools::tags$label("Name", htmltools::tags$input(type = "text", name = "name")),
          htmltools::tags$br(),
          htmltools::tags$label("File", htmltools::tags$input(type = "file", name = "file")),
          htmltools::tags$br(),
          htmltools::tags$button(type = "submit", "Send")
        )
      )
    )
    Response(
      paste0("<!DOCTYPE html>\n", as.character(page)),
      headers = c("Content-Type" = "text/html; charset=utf-8")
    )
  }) |>
  post("/multipart", \(req) {
    Response(paste(capture.output(str(parse_multipart(req))), collapse = "\n"))
  }) |>
  post("/urlencoded", \(req) {
    Response(paste(capture.output(str(parse_urlencoded(req))), collapse = "\n"))
  }) |>
  get("/whoami", \(req) {
    Response(paste("You sent", req$method, req$path, "with query", req$query))
  }) |>
  get("/json", \(req) {
    Response(
      '{"ok":true}',
      status = 201L,
      headers = c("Content-Type" = "application/json")
    )
  }) |>
  # step 5: raw body
  get("/bytes", \(req) Response(as.raw(c(0x48, 0x69, 0x0a)))) |>
  # step 6: path parameters
  get("/users/:id", \(req) Response(paste("User", req$params$id))) |>
  # repeated header names are all sent
  get("/cookies", \(req) {
    Response(
      "cookies set",
      headers = c("Set-Cookie" = "a=1", "Set-Cookie" = "b=2")
    )
  }) |>
  # empty body: no default Content-Type
  get("/empty", \(req) Response(status = 204L)) |>
  get("/redirect", \(req) {
    Response(status = 301L, headers = c(Location = "/hello"))
  }) |>
  # step 3: R error -> 500, server keeps running
  get("/error", \(req) stop("boom")) |>
  # not a Response -> 500, server keeps running
  get("/not-response", \(req) "plain string")

app <- App(routes = routes) |>
  # /static/... is served from dev/www/static/...
  static("dev/www") |>
  websocket(
    on_open = \(ws, req) message("websocket ", ws@id, " open on ", req$path),
    on_message = \(ws, msg) send(ws, msg), # echo
    on_close = \(ws) message("websocket ", ws@id, " closed")
  ) |>
  on_stop(\() {
    cat("Cleaning up\n")
    mirai::daemons(0L)
  })

run(app, port = 3000L)
