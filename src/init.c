#include <R.h>
#include <Rinternals.h>
#include <R_ext/Rdynload.h>

extern SEXP start_(SEXP url, SEXP app);
extern SEXP poll_(SEXP ptr, SEXP ms);
extern SEXP stop_(SEXP ptr);
extern SEXP ws_send_(SEXP ptr, SEXP id, SEXP data);
extern SEXP ws_open_(SEXP ptr, SEXP id);
extern SEXP http_reply_(SEXP ptr, SEXP id, SEXP res);
extern SEXP form_multipart_(SEXP body);
extern SEXP form_urlencoded_(SEXP body);

static const R_CallMethodDef CallEntries[] = {
  {"start_",   (DL_FUNC) &start_,   2},
  {"poll_",    (DL_FUNC) &poll_,    2},
  {"stop_",    (DL_FUNC) &stop_,    1},
  {"ws_send_", (DL_FUNC) &ws_send_, 3},
  {"ws_open_", (DL_FUNC) &ws_open_, 2},
  {"http_reply_", (DL_FUNC) &http_reply_, 3},
  {"form_multipart_", (DL_FUNC) &form_multipart_, 1},
  {"form_urlencoded_", (DL_FUNC) &form_urlencoded_, 1},
  {NULL, NULL, 0}
};

void R_init_mongoose(DllInfo *dll) {
  R_registerRoutines(
    dll,          // DllInfo
    NULL,         // .C
    CallEntries,  // .Call
    NULL,         // Fortran
    NULL          // External
  );
  R_useDynamicSymbols(dll, FALSE);
}
