# Static files

`static()` serves files from a directory for requests under `/<target>/`.

```r
app <- App() |>
  static("www", target = "static")
```

## Several directories

Call `static()` once per directory to serve several:

```r
app <- App() |>
  static("www", target = "static") |>
  static("uploads", target = "uploads")
```

Calling it again with the same `target` replaces that target's directory.
When targets are nested, e.g. `"assets"` and `"assets/img"`, the longer one
is matched first.

## How paths map to files

The target is removed from the request path, and the rest is looked up under
the directory. With `static("www", target = "static")`, `/static/app.css` is
read from `www/app.css`. A typical layout:

```
www/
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
