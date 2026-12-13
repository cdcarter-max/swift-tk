#ifndef CTK_BRIDGE_H
#define CTK_BRIDGE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// A C interface to the parts of Tcl/Tk that SwiftTk uses. This header doesn't
// include `tcl.h`, so its types are the same for Tcl 8.6 and Tcl 9.

typedef struct CTkInterp CTkInterp;
typedef struct CTkObj CTkObj;

/// A function that handles a call from Tk to Swift. `id` is the number of the
/// Swift closure. Returns true to stop Tk from running other bindings for the event.
typedef bool (*CTkHandler)(int64_t id, CTkObj *const *args, int count);

/// Creates an interpreter with Tk loaded. Returns NULL on failure, in which
/// case `*error` is a message that the caller must `free`.
CTkInterp *ctk_create(const char *program, CTkHandler handler, char **error);

/// The name of the command that forwards `<name> <id> args...` to the handler.
extern const char *const ctk_callback_command;

/// Sets what the callback returns to Tcl. Call this last in the handler, because
/// another callback that runs in between would take the result. Takes ownership
/// of `result`.
void ctk_set_callback_result(CTkObj *result);

int ctk_major_version(void);

// A new object doesn't have an owner. `ctk_obj_list` and `ctk_eval` take
// ownership of the objects that are passed to them.
CTkObj *ctk_obj_string(const char *utf8, size_t length);
CTkObj *ctk_obj_int(int64_t value);
CTkObj *ctk_obj_double(double value);
CTkObj *ctk_obj_list(CTkObj *const *items, int count);

/// Returns a UTF-8 copy of the string. The caller must `free` the copy.
char *ctk_obj_copy_string(CTkObj *obj, size_t *length);

/// Runs a command. Tcl doesn't parse or substitute the words.
bool ctk_eval(CTkInterp *interp, CTkObj *const *words, int count);

/// Returns the result or the error message of the last call to `ctk_eval`.
CTkObj *ctk_result(CTkInterp *interp);

/// Gets the elements of a list. The elements are valid until `obj` changes.
bool ctk_list_elements(CTkObj *obj, CTkObj ***items, int *count);

// Global variables, which connect the values of controls to Swift.
void ctk_var_set(CTkInterp *interp, const char *name, CTkObj *value);
CTkObj *ctk_var_get(CTkInterp *interp, const char *name);
/// Calls the handler with `id` each time that Tk writes to the variable.
void ctk_var_trace(CTkInterp *interp, const char *name, int64_t id);
/// Deletes the variable and its trace.
void ctk_var_unset(CTkInterp *interp, const char *name, int64_t id);

/// Handles one event. If `wait` is true, waits until there is an event.
/// Returns false if there were no events.
bool ctk_do_one_event(bool wait);

/// Registers the main dispatch queue, which runs tasks that are isolated to the
/// main actor, with Tk's event loop. This function has no effect on macOS, where
/// Tk uses the main run loop.
void ctk_integrate_main_queue(void);

#endif
