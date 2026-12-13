#include "CTkBridge.h"

#include <stdlib.h>
#include <string.h>
#include <tcl.h>

// Declared here because `tk.h` includes the X11 headers.
extern int Tk_Init(Tcl_Interp *interp);

#if TCL_MAJOR_VERSION < 9 && !defined(TCL_SIZE_MAX)
typedef int Tcl_Size;
#endif

#define INTERP(x) ((Tcl_Interp *)(x))
#define OBJ(x) ((Tcl_Obj *)(x))

const char *const ctk_callback_command = "::swifttk_call";

static CTkHandler installed_handler = NULL;

// MARK: Strings

static Tcl_Encoding utf8_encoding(void) {
    static Tcl_Encoding encoding = NULL;
    if (encoding == NULL) encoding = Tcl_GetEncoding(NULL, "utf-8");
    return encoding;
}

// Tcl's internal encoding is almost UTF-8. It differs for NUL, and in 8.6 for
// characters outside the BMP. Only strings containing those need converting.
CTkObj *ctk_obj_string(const char *utf8, size_t length) {
    for (size_t i = 0; i < length; i++) {
        unsigned char byte = (unsigned char)utf8[i];
        if (byte == 0 || byte >= 0xF0) {
            Tcl_DString buffer;
            Tcl_ExternalToUtfDString(utf8_encoding(), utf8, (Tcl_Size)length, &buffer);
            Tcl_Obj *obj = Tcl_NewStringObj(Tcl_DStringValue(&buffer), Tcl_DStringLength(&buffer));
            Tcl_DStringFree(&buffer);
            return (CTkObj *)obj;
        }
    }
    return (CTkObj *)Tcl_NewStringObj(utf8, (Tcl_Size)length);
}

static char *copy_bytes(const char *bytes, size_t length) {
    char *copy = malloc(length + 1);
    if (copy == NULL) abort();
    memcpy(copy, bytes, length);
    copy[length] = '\0';
    return copy;
}

char *ctk_obj_copy_string(CTkObj *obj, size_t *length) {
    Tcl_Size size = 0;
    const char *bytes = Tcl_GetStringFromObj(OBJ(obj), &size);
    for (Tcl_Size i = 0; i < size; i++) {
        unsigned char byte = (unsigned char)bytes[i];
        if (byte == 0xC0 || byte == 0xED) {
            Tcl_DString buffer;
            Tcl_UtfToExternalDString(utf8_encoding(), bytes, size, &buffer);
            *length = (size_t)Tcl_DStringLength(&buffer);
            char *copy = copy_bytes(Tcl_DStringValue(&buffer), *length);
            Tcl_DStringFree(&buffer);
            return copy;
        }
    }
    *length = (size_t)size;
    return copy_bytes(bytes, *length);
}

// MARK: Other objects

CTkObj *ctk_obj_int(int64_t value) { return (CTkObj *)Tcl_NewWideIntObj((Tcl_WideInt)value); }
CTkObj *ctk_obj_double(double value) { return (CTkObj *)Tcl_NewDoubleObj(value); }

CTkObj *ctk_obj_list(CTkObj *const *items, int count) {
    return (CTkObj *)Tcl_NewListObj(count, (Tcl_Obj *const *)items);
}

bool ctk_list_elements(CTkObj *obj, CTkObj ***items, int *count) {
    Tcl_Size size = 0;
    Tcl_Obj **elements = NULL;
    if (Tcl_ListObjGetElements(NULL, OBJ(obj), &size, &elements) != TCL_OK) return false;
    *items = (CTkObj **)elements;
    *count = (int)size;
    return true;
}

// MARK: Interpreter

// What the running callback returns to Tcl, or NULL.
static Tcl_Obj *callback_result = NULL;

void ctk_set_callback_result(CTkObj *result) {
    Tcl_IncrRefCount(OBJ(result));
    if (callback_result != NULL) Tcl_DecrRefCount(callback_result);
    callback_result = OBJ(result);
}

static int callback_command(ClientData data, Tcl_Interp *interp, int objc, Tcl_Obj *const objv[]) {
    (void)data;
    Tcl_WideInt id = 0;
    if (objc < 2) {
        Tcl_WrongNumArgs(interp, 1, objv, "id ?arg ...?");
        return TCL_ERROR;
    }
    if (Tcl_GetWideIntFromObj(interp, objv[1], &id) != TCL_OK) return TCL_ERROR;
    // The handler may run commands that release the words we were given.
    for (int i = 0; i < objc; i++) Tcl_IncrRefCount(objv[i]);
    bool stop = installed_handler((int64_t)id, (CTkObj *const *)(objv + 2), objc - 2);
    for (int i = 0; i < objc; i++) Tcl_DecrRefCount(objv[i]);
    Tcl_ResetResult(interp);
    if (callback_result != NULL) {
        Tcl_SetObjResult(interp, callback_result);
        Tcl_DecrRefCount(callback_result);
        callback_result = NULL;
    }
    return stop ? TCL_BREAK : TCL_OK;
}

#ifdef __APPLE__

#include <unistd.h>

// Apps opened from the Finder have /dev/null as their standard input. Tk takes
// that as a sign that it was started as a developer tool: it opens a window with
// a Tcl console, or sends all further output to /dev/null. Neither suits an app,
// so let Tk see a pipe while it starts.
static int start_tk(Tcl_Interp *interp) {
    int original = dup(STDIN_FILENO);
    int ends[2];
    if (pipe(ends) == 0) {
        dup2(ends[0], STDIN_FILENO);
        close(ends[0]);
        close(ends[1]);
    }
    int status = Tk_Init(interp);
    if (original >= 0) {
        dup2(original, STDIN_FILENO);
        close(original);
    }
    return status;
}

#else

static int start_tk(Tcl_Interp *interp) { return Tk_Init(interp); }

#endif

CTkInterp *ctk_create(const char *program, CTkHandler handler, char **error) {
    installed_handler = handler;
    Tcl_FindExecutable(program);
    Tcl_Interp *interp = Tcl_CreateInterp();
    if (Tcl_Init(interp) != TCL_OK || start_tk(interp) != TCL_OK) {
        const char *message = Tcl_GetStringResult(interp);
        *error = copy_bytes(message, strlen(message));
        Tcl_DeleteInterp(interp);
        return NULL;
    }
    Tcl_CreateObjCommand(interp, ctk_callback_command, callback_command, NULL, NULL);
    return (CTkInterp *)interp;
}

int ctk_major_version(void) {
    int major = 0;
    Tcl_GetVersion(&major, NULL, NULL, NULL);
    return major;
}

bool ctk_eval(CTkInterp *interp, CTkObj *const *words, int count) {
    Tcl_Obj *const *objv = (Tcl_Obj *const *)words;
    for (int i = 0; i < count; i++) Tcl_IncrRefCount(objv[i]);
    int status = Tcl_EvalObjv(INTERP(interp), count, objv, TCL_EVAL_GLOBAL);
    for (int i = 0; i < count; i++) Tcl_DecrRefCount(objv[i]);
    return status == TCL_OK;
}

CTkObj *ctk_result(CTkInterp *interp) { return (CTkObj *)Tcl_GetObjResult(INTERP(interp)); }

// MARK: Variables

static char *variable_written(ClientData data, Tcl_Interp *interp, const char *name1,
                              const char *name2, int flags) {
    (void)interp; (void)name1; (void)name2; (void)flags;
    installed_handler((int64_t)(intptr_t)data, NULL, 0);
    return NULL;
}

void ctk_var_set(CTkInterp *interp, const char *name, CTkObj *value) {
    Tcl_SetVar2Ex(INTERP(interp), name, NULL, OBJ(value), TCL_GLOBAL_ONLY);
}

CTkObj *ctk_var_get(CTkInterp *interp, const char *name) {
    return (CTkObj *)Tcl_GetVar2Ex(INTERP(interp), name, NULL, TCL_GLOBAL_ONLY);
}

void ctk_var_trace(CTkInterp *interp, const char *name, int64_t id) {
    Tcl_TraceVar2(INTERP(interp), name, NULL, TCL_GLOBAL_ONLY | TCL_TRACE_WRITES,
                  variable_written, (ClientData)(intptr_t)id);
}

void ctk_var_unset(CTkInterp *interp, const char *name, int64_t id) {
    Tcl_UntraceVar2(INTERP(interp), name, NULL, TCL_GLOBAL_ONLY | TCL_TRACE_WRITES,
                    variable_written, (ClientData)(intptr_t)id);
    Tcl_UnsetVar2(INTERP(interp), name, NULL, TCL_GLOBAL_ONLY);
}

// MARK: Event loop

bool ctk_do_one_event(bool wait) {
    return Tcl_DoOneEvent(TCL_ALL_EVENTS | (wait ? 0 : TCL_DONT_WAIT)) != 0;
}

#ifdef __linux__

#include <fcntl.h>
#include <unistd.h>

// The hooks libdispatch provides for embedding its main queue in another run
// loop. CoreFoundation uses the same pair.
extern int _dispatch_get_main_queue_handle_4CF(void);
extern void _dispatch_main_queue_callback_4CF(void *message);

static void main_queue_ready(ClientData data, int mask) {
    (void)mask;
    uint64_t wakeups;
    ssize_t ignored = read((int)(intptr_t)data, &wakeups, sizeof wakeups);
    (void)ignored;
    _dispatch_main_queue_callback_4CF(NULL);
}

void ctk_integrate_main_queue(void) {
    int fd = _dispatch_get_main_queue_handle_4CF();
    // There is no handle if the program started from an async `main`, which
    // leaves the main queue to libdispatch's own threads.
    if (fcntl(fd, F_GETFD) == -1) return;
    Tcl_CreateFileHandler(fd, TCL_READABLE, main_queue_ready, (ClientData)(intptr_t)fd);
}

#else

void ctk_integrate_main_queue(void) {}

#endif
