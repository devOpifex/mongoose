#ifndef MONGOOSE_R_HANDLER_H
#define MONGOOSE_R_HANDLER_H

#define R_NO_REMAP
#include <Rinternals.h>
#include "mongoose.h"

// Points into the R routes list, which the external pointer's protected
// slot keeps alive: no copies, nothing to free per route.
// Most :params one route can have; the Route validator enforces it in R
#define MAX_PARAMS 15

typedef struct {
  const char *method;  // "GET", ..., or "ALL"
  const char *path;    // mg_match pattern, each :param turned into *
  int n_params;        // number of :params, counted in R
  SEXP handler;        // R function(server, id, req), from wrap_handler
} route_t;

typedef struct {
  const char *root_dir;  // "/target=directory", for mg_http_serve_dir
  const char *target;    // mg_match pattern, e.g. "/static/#"
} static_t;

typedef struct {
  const char *path;  // upgrade path, e.g. "/ws"
  SEXP on_open;      // R function(server, id, req)
  SEXP on_message;   // R function(server, id, msg)
  SEXP on_close;     // R function(server, id)
} websocket_t;

// The C-side app: only what mongoose needs from the R App
typedef struct {
  route_t *routes;
  int n_routes;
  static_t *statics;      // longest target first; n_statics 0 when no static()
  int n_statics;
  websocket_t websocket;  // path NULL when no websocket() was set
  size_t max_body;        // bytes, set by max_body(); 413 past it
  SEXP not_found;         // wrapped handler, R_NilValue for the built-in 404
} app_t;

typedef struct {
  struct mg_mgr mgr;
  app_t app;
  SEXP self;     // the extptr wrapping this server, handed to ws callbacks;
                 // not protected (no cycle): run() and Connections hold it
  int stopping;  // set while mg_mgr_free closes everything: no R callbacks
} server_t;

// Flags in c->data[0] of an HTTP connection whose reply waits on a promise.
// mongoose only uses the end of c->data (static file sizes) for routes' conns.
#define CONN_DEFERRED 1  // reply pending: http_reply_ sends it
#define CONN_CLOSE 2     // client sent Connection: close, drain after reply

void ev_handler(struct mg_connection *c, int ev, void *ev_data);
int has_deferred(server_t *srv);
SEXP mkstr(struct mg_str s);

#endif
