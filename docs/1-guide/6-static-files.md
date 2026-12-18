# Static files

`static()` serves files from a directory for requests under `/<target>/`.

```r
app <- App(routes = routes) |>
  static("www", target = "static")
```

## How paths map to files

The full request path is looked up under the directory. With the call
above, `/static/app.css` is read from `www/static/app.css`, not
`www/app.css`. A typical layout:

```
www/
  static/
    app.css
    app.js
    logo.png
```

## Directories

A request for a directory serves its `index.html`. Directories are never
listed.

## Routes first

Static files are served only for requests that no route matched, and they
skip middleware.

See also: [static](../reference/static.html).
