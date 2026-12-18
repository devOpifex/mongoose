# JSON API

A to-do list API kept in memory. It shows routes for each method, `:id`
parameters, JSON bodies with yyjsonr, and status codes. Install
yyjsonr with `install.packages("yyjsonr")`.

```r
library(mongoose)

todos <- new.env()
next_id <- 0L

json <- c("Content-Type" = "application/json")

to_json <- function(x) {
  yyjsonr::write_json_str(x, opts = yyjsonr::opts_write_json(auto_unbox = TRUE))
}

routes <- Routes() |>
  GET("/todos", \(req) {
    Response(to_json(unname(as.list(todos))), headers = json)
  }) |>
  POST("/todos", \(req) {
    body <- yyjsonr::read_json_str(rawToChar(req@body))
    if (is.null(body$title)) {
      return(Response('{"error":"title is required"}', 400L, json))
    }
    next_id <<- next_id + 1L
    todo <- list(id = next_id, title = body$title, done = FALSE)
    todos[[as.character(next_id)]] <- todo
    Response(to_json(todo), 201L, json)
  }) |>
  PATCH("/todos/:id", \(req) {
    todo <- todos[[req@params$id]]
    if (is.null(todo)) {
      return(Response('{"error":"not found"}', 404L, json))
    }
    todo$done <- TRUE
    todos[[req@params$id]] <- todo
    Response(to_json(todo), headers = json)
  }) |>
  DELETE("/todos/:id", \(req) {
    if (is.null(todos[[req@params$id]])) {
      return(Response(status = 404L))
    }
    rm(list = req@params$id, envir = todos)
    Response(status = 204L)
  })

run(App(routes = routes), port = 3000L)
```

## Try it

```sh
curl -d '{"title":"Write docs"}' http://127.0.0.1:3000/todos
# {"id":1,"title":"Write docs","done":false}

curl http://127.0.0.1:3000/todos
# [{"id":1,"title":"Write docs","done":false}]

curl -X PATCH http://127.0.0.1:3000/todos/1
# {"id":1,"title":"Write docs","done":true}

curl -i -X DELETE http://127.0.0.1:3000/todos/1
# HTTP/1.1 204 No Content

curl -i -d '{}' http://127.0.0.1:3000/todos
# HTTP/1.1 400 Bad Request
```

Malformed JSON makes `read_json_str()` error, which the server turns into a
`500`. Wrap it in `tryCatch()` to answer `400` instead.

See also: [Routing](../1-guide/0-routing.md),
[Requests](../1-guide/1-requests.md), [Responses](../1-guide/2-responses.md).
