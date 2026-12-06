/*
 * bnet-session.exe: the part of a desktop that Wine's virtual desktop lacks.
 *
 * Everything in the stream runs inside one Wine virtual desktop. Two things a
 * real desktop does are missing there, and this program does them. It has no
 * window and runs for as long as the session does.
 *
 * 1. It keeps the desktop alive. Wine closes a virtual desktop about a second
 *    after the last program on it has exited. With Battle.net set to exit when
 *    a game starts, the game is the last program, so closing the game took the
 *    whole desktop away: the stream showed an empty screen and Battle.net had
 *    to be started from nothing. This program is always the last one.
 *
 * 2. It gives the keyboard back to a program when Wine's taskbar has taken
 *    it. When the active window is hidden or goes away and no other window
 *    can take over, Wine makes its own taskbar the foreground window, and
 *    then refuses every program's request to become the foreground window
 *    until the user clicks one (WineHQ bug 60941). World of Warcraft hides
 *    and shows its window on startup, lost the foreground that way, and sat
 *    on its login screen until it was clicked.
 *
 *    The taskbar cannot be activated by clicking it, the Start menu or its
 *    buttons, so the taskbar in the foreground always means this has
 *    happened. Then the top window of a program is made the foreground
 *    window. When nothing has the foreground at all (or the desktop itself
 *    has it), only a window that has just appeared is activated, as a window
 *    manager would do for a new window.
 *
 * It never takes the keyboard away from a program.
 */
#include <windows.h>

#define MAX_WINDOWS 256
#define POLL_MS 200

static HWND seen[MAX_WINDOWS], now[MAX_WINDOWS];
static int seen_count, now_count;
static DWORD shell_pid;   /* the process that draws the taskbar */
static HWND tried;        /* the window activated on the last pass, if any */

static DWORD window_pid(HWND hwnd)
{
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    return pid;
}

/* A window that a user could switch to: visible, not minimised, usable, and
   not a tooltip, menu or other helper window. */
static BOOL is_app_window(HWND hwnd)
{
    LONG style = GetWindowLongW(hwnd, GWL_STYLE);
    LONG ex = GetWindowLongW(hwnd, GWL_EXSTYLE);
    RECT r;

    if (!(style & WS_VISIBLE) || (style & (WS_MINIMIZE | WS_DISABLED))) return FALSE;
    if (ex & (WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW)) return FALSE;
    if (!GetWindowRect(hwnd, &r) || r.right <= r.left || r.bottom <= r.top) return FALSE;
    return window_pid(hwnd) != shell_pid;
}

/*
 * Makes a window the foreground window.
 *
 * Wine refuses SetForegroundWindow() from a program that is not in the
 * foreground itself and has had no keyboard or mouse input since the
 * foreground last changed (server/queue.c, set_foreground_window). That is
 * the rule that keeps the game out once the taskbar has the foreground, and
 * it would keep this program out too. The same rule lets every window become
 * the foreground window once. So this program first puts a new, hidden window
 * of its own in the foreground, which makes it the foreground program, and
 * the foreground program may hand the foreground on.
 */
static void activate(HWND hwnd)
{
    HWND own = CreateWindowExW(WS_EX_TOOLWINDOW, L"Static", NULL, WS_POPUP,
                               0, 0, 0, 0, NULL, NULL, GetModuleHandleW(NULL), NULL);
    if (own) SetForegroundWindow(own);
    SetForegroundWindow(hwnd);
    if (own) DestroyWindow(own);
}

/* EnumWindows goes from the top of the stack down. */
static BOOL CALLBACK collect(HWND hwnd, LPARAM unused)
{
    (void)unused;
    if (now_count < MAX_WINDOWS && is_app_window(hwnd)) now[now_count++] = hwnd;
    return TRUE;
}

static BOOL was_seen(HWND hwnd)
{
    int i;
    for (i = 0; i < seen_count; i++) if (seen[i] == hwnd) return TRUE;
    return FALSE;
}

int WINAPI WinMain(HINSTANCE inst, HINSTANCE prev, LPSTR cmdline, int show)
{
    (void)inst; (void)prev; (void)cmdline; (void)show;

    /* One per desktop. */
    CreateMutexW(NULL, TRUE, L"bnet-session");
    if (GetLastError() == ERROR_ALREADY_EXISTS) return 0;

    for (;;) {
        HWND fg = GetForegroundWindow();
        HWND tray = FindWindowW(L"Shell_TrayWnd", NULL);
        HWND target = NULL;
        int i;

        shell_pid = tray ? window_pid(tray) : 0;
        now_count = 0;
        EnumWindows(collect, 0);

        if (tray && fg == tray) {
            /* Wine handed the foreground to the taskbar. */
            if (now_count) target = now[0];
        } else if (!fg || fg == GetDesktopWindow()) {
            for (i = 0; i < now_count && !target; i++)
                if (!was_seen(now[i])) target = now[i];
        }

        /* One try per window and state: a window that does not take the
           foreground is left alone until something else changes. */
        if (target && target != tried) activate(target);
        tried = target;

        for (i = 0; i < now_count; i++) seen[i] = now[i];
        seen_count = now_count;
        Sleep(POLL_MS);
    }
}
