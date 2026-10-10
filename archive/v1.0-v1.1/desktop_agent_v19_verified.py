import base64
import json
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

import mss
import mss.tools
import pyautogui
from openai import OpenAI
from pywinauto import Desktop
import browser_controller
from safety import safety_check, log_event
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
# ============================================================
# DesktopAgent v0.19
# Hybrid Windows Control
#
# Priority:
# 1. Windows UI Automation
# 2. Vision
# 3. Mouse / keyboard fallback
# 4. Observe again and verify
# ============================================================

client = OpenAI()

pyautogui.FAILSAFE = True
pyautogui.PAUSE = 0.25

SCREENSHOT_DIR = Path("screenshots")
SCREENSHOT_DIR.mkdir(exist_ok=True)

MAX_STEPS = 32

ALLOWED_APPS = {
    "notepad": "notepad.exe",
    "calculator": "calc.exe",
    "explorer": "explorer.exe",
}


# ============================================================
# SCREEN
# ============================================================

def capture_screen():
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    path = SCREENSHOT_DIR / f"agent_{timestamp}.png"

    with mss.mss() as sct:
        monitor = sct.monitors[0]
        image = sct.grab(monitor)

        mss.tools.to_png(
            image.rgb,
            image.size,
            output=str(path)
        )

    return path


def encode_image(path):
    with open(path, "rb") as f:
        return base64.b64encode(f.read()).decode("utf-8")


# ============================================================
# WINDOWS UI AUTOMATION
# ============================================================

def get_desktop():
    return Desktop(backend="uia")


def list_windows():
    results = []

    try:
        for window in get_desktop().windows():

            try:
                title = window.window_text().strip()

                if not title:
                    continue

                results.append({
                    "title": title,
                    "control_type":
                        window.element_info.control_type,
                    "handle": window.handle
                })

            except Exception:
                continue

    except Exception as e:
        return {
            "success": False,
            "error": str(e),
            "windows": []
        }

    return {
        "success": True,
        "windows": results[:50]
    }

def find_window(title_contains):
    target = title_contains.lower()

    for window in get_desktop().windows():

        try:
            title = window.window_text().strip()

            if target in title.lower():
                return window

        except Exception:
            continue

    return None


def inspect_window(title_contains):
    window = find_window(title_contains)

    if window is None:
        return {
            "success": False,
            "message": "Window not found."
        }

    controls = []

    try:
        descendants = window.descendants()

        for control in descendants[:300]:

            try:
                name = control.window_text().strip()
                control_type = (
                    control.element_info.control_type
                )

                if not name and not control_type:
                    continue

                controls.append({
                    "name": name[:200],
                    "control_type": control_type
                })

            except Exception:
                continue

    except Exception as e:
        return {
            "success": False,
            "message": str(e)
        }

    return {
        "success": True,
        "window": window.window_text(),
        "controls": controls
    }


def focus_window(title_contains):
    window = find_window(title_contains)

    if window is None:
        return {
            "success": False,
            "message": "Window not found."
        }

    try:
        window.set_focus()

        return {
            "success": True,
            "message":
                f"Focused {window.window_text()}."
        }

    except Exception as e:
        return {
            "success": False,
            "message": str(e)
        }


def click_control(
    title_contains,
    control_name,
    control_type=None
):
    window = find_window(title_contains)

    if window is None:
        return {
            "success": False,
            "message": "Window not found."
        }

    wanted = control_name.lower()

    try:
        for control in window.descendants():

            try:
                name = control.window_text().strip()

                if wanted not in name.lower():
                    continue

                actual_type = (
                    control.element_info.control_type
                )

                if (
                    control_type
                    and actual_type.lower()
                    != control_type.lower()
                ):
                    continue

                try:
                    control.invoke()

                except Exception:
                    control.click_input()

                return {
                    "success": True,
                    "message":
                        f"Activated UI control '{name}' "
                        f"in '{window.window_text()}'."
                }

            except Exception:
                continue

    except Exception as e:
        return {
            "success": False,
            "message": str(e)
        }

    return {
        "success": False,
        "message":
            f"Control '{control_name}' not found."
    }


# ============================================================
# TOOL DEFINITIONS
# ============================================================

TOOLS = [

    {
        "type": "function",
        "name": "browser_open",
        "description": "Open a URL in the Playwright browser. Use this for web navigation instead of mouse clicks.",
        "parameters": {
            "type": "object",
            "properties": {
                "url": {
                    "type": "string"
                }
            },
            "required": ["url"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "browser_state",
        "description": "Read the current browser page title, URL and visible text from the DOM. Use this to inspect and verify the current web page.",
        "parameters": {
            "type": "object",
            "properties": {},
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "browser_fill",
        "description": "Fill a browser input field using its label, placeholder or accessible name. Prefer this over mouse and keyboard for web forms.",
        "parameters": {
            "type": "object",
            "properties": {
                "label": {
                    "type": "string"
                },
                "text": {
                    "type": "string"
                }
            },
            "required": ["label", "text"],
            "additionalProperties": False
        }
    },
    {
        "type": "function",
        "name": "list_windows",
        "description":
            "List visible Windows application windows using "
            "Windows UI Automation. Prefer this over guessing "
            "from the screenshot.",
        "parameters": {
            "type": "object",
            "properties": {},
            "additionalProperties": False
        }
    },
    {
        "type": "function",
        "name": "browser_press",
        "description": "Press a keyboard key in the browser. Use Enter to submit searches after filling a search field.",
        "parameters": {
            "type": "object",
            "properties": {
                "key": {
                    "type": "string",
                    "enum": [
                        "Enter",
                        "Tab",
                        "Escape",
                        "ArrowUp",
                        "ArrowDown",
                        "ArrowLeft",
                        "ArrowRight"
                    ]
                }
            },
            "required": ["key"],
            "additionalProperties": False
        }
    },
    {
        "type": "function",
        "name": "browser_click",
        "description": "Click visible text on the current web page using the DOM. Prefer this over coordinate clicks for websites.",
        "parameters": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string"
                }
            },
            "required": ["text"],
            "additionalProperties": False
        }
    },
    {
        "type": "function",
        "name": "inspect_window",
        "description":
            "Inspect the UI controls belonging to a visible "
            "window. Use this before clicking coordinates when "
            "possible.",
        "parameters": {
            "type": "object",
            "properties": {
                "title_contains": {
                    "type": "string"
                }
            },
            "required": ["title_contains"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "focus_window",
        "description":
            "Bring an existing window into focus.",
        "parameters": {
            "type": "object",
            "properties": {
                "title_contains": {
                    "type": "string"
                }
            },
            "required": ["title_contains"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "click_control",
        "description":
            "Activate a named Windows UI control. Prefer this "
            "over clicking screen coordinates.",
        "parameters": {
            "type": "object",
            "properties": {
                "title_contains": {
                    "type": "string"
                },
                "control_name": {
                    "type": "string"
                },
                "control_type": {
                    "type": ["string", "null"]
                }
            },
            "required": [
                "title_contains",
                "control_name",
                "control_type"
            ],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "open_app",
        "description":
            "Open an application from the safe allowlist.",
        "parameters": {
            "type": "object",
            "properties": {
                "app": {
                    "type": "string",
                    "enum": list(ALLOWED_APPS.keys())
                }
            },
            "required": ["app"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "type_text",
        "description":
            "Type text into the currently focused application.",
        "parameters": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string"
                }
            },
            "required": ["text"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "press_key",
        "description":
            "Press one allowed keyboard key.",
        "parameters": {
            "type": "object",
            "properties": {
                "key": {
                    "type": "string",
                    "enum": [
                        "enter",
                        "tab",
                        "escape",
                        "backspace",
                        "up",
                        "down",
                        "left",
                        "right"
                    ]
                }
            },
            "required": ["key"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "click",
        "description":
            "Fallback only. Click screen coordinates when UI "
            "Automation cannot access the target.",
        "parameters": {
            "type": "object",
            "properties": {
                "x": {"type": "integer"},
                "y": {"type": "integer"}
            },
            "required": ["x", "y"],
            "additionalProperties": False
        }
    },

    {
        "type": "function",
        "name": "finish_task",
        "description":
            "Finish only after the current state provides "
            "evidence that the user's task is complete.",
        "parameters": {
            "type": "object",
            "properties": {
                "summary": {
                    "type": "string"
                }
            },
            "required": ["summary"],
            "additionalProperties": False
        }
    }
]


# ============================================================
# TOOL EXECUTION
# ============================================================

def execute_tool(name, args):

    safety_action = {
        "browser_fill": "browser_fill",
        "browser_click": "click",
        "click_control": "click_control",
        "type_text": "type_text",
    }.get(name, name)

    safety = safety_check(
        safety_action,
        f"Tool: {name} | Args: {args}"
    )

    if not safety["allowed"]:
        return {
            "success": False,
            "blocked": True,
            "safety_level": safety["level"],
            "message": safety["message"]
        }

    if name == "browser_open":
        return browser_controller.browser_open(
            args["url"]
        )

    if name == "browser_state":
        return browser_controller.browser_state()
    if name == "browser_fill":
        return browser_controller.browser_fill(
            args["label"],
            args["text"]
        )
    if name == "browser_press":
        return browser_controller.browser_press(
            args["key"]
        )
    if name == "browser_click":
        return browser_controller.browser_click(
            args["text"]
        )
    if name == "list_windows":
        return list_windows()

    if name == "inspect_window":
        return inspect_window(
            args["title_contains"]
        )

    if name == "focus_window":
        return focus_window(
            args["title_contains"]
        )

    if name == "click_control":
        return click_control(
            args["title_contains"],
            args["control_name"],
            args.get("control_type")
        )

    if name == "open_app":

        app = args["app"]

        if app not in ALLOWED_APPS:
            return {
                "success": False,
                "message": "Application blocked."
            }

        before_handles = {
            window["handle"]
            for window in list_windows().get("windows", [])
            if "handle" in window
        }
        subprocess.Popen(
            [ALLOWED_APPS[app]]
        )

        detected_window = None

        for _ in range(10):
            time.sleep(0.5)

            current_windows = list_windows()

            if not current_windows.get("success"):
                continue

            for window in current_windows.get("windows", []):
                title = window.get("title", "")

                if (
                    window.get("handle") not in before_handles
                    and "desktop_agent_" not in title.lower()
                ):
                    detected_window = title
                    break

            if detected_window:
                break

        return {
            "success": True,
            "message": f"Opened {app}.",
            "detected_window": detected_window
        }
    if name == "type_text":

        text = args["text"]

        active_title = ""

        try:
            active_window = get_desktop().get_active()
            active_title = active_window.window_text().strip()
        except Exception:
            pass

        protected_title_fragments = (
            "desktop_agent_",
            ".py",
            "safety",
            "browser_controller"
        )

        if any(
            fragment in active_title.lower()
            for fragment in protected_title_fragments
        ):
            return {
                "success": False,
                "message":
                    "Refusing to type into a protected source-code document."
            }

        if len(text) > 2000:
            return {
                "success": False,
                "message":
                    "Text exceeds safety limit."
            }

        pyautogui.write(
            text,
            interval=0.025
        )

        return {
            "success": True,
            "message":
                f"Typed {len(text)} characters."
        }
    if name == "press_key":

        pyautogui.press(
            args["key"]
        )

        return {
            "success": True,
            "message":
                f"Pressed {args['key']}."
        }

    if name == "click":

        x = args["x"]
        y = args["y"]

        width, height = pyautogui.size()

        if not (
            0 <= x < width
            and 0 <= y < height
        ):
            return {
                "success": False,
                "message":
                    "Coordinates outside primary screen."
            }

        pyautogui.click(x, y)

        return {
            "success": True,
            "message":
                f"Clicked ({x}, {y})."
        }

    return {
        "success": False,
        "message": "Unknown tool."
    }


# ============================================================
# AGENT INSTRUCTIONS
# ============================================================

SYSTEM_INSTRUCTIONS = """
You are DesktopAgent v0.19, a Windows computer agent.

You operate using:

OBSERVE -> REASON -> ACT -> VERIFY

You have two ways to understand the computer:

A. Windows UI Automation
B. Visual screenshots

Prefer UI Automation whenever it can reliably identify
the desired window or control.

Recommended hierarchy:

1. Use the CURRENT UI Automation state already provided to you.
2. inspect_window only when detailed controls are actually needed.
3. focus_window / click_control when the target is already known.
4. screenshot understanding when UI Automation is insufficient.
5. coordinate click only as a fallback.

Efficiency rules:

- Do not call list_windows merely to rediscover windows already present
  in the CURRENT UI Automation state.

- Do not inspect the same window repeatedly unless its state may have
  changed or verification requires new evidence.

- After open_app succeeds and returns detected_window, use that result
  directly instead of searching for the window again.

- If the previous tool result already proves the required state,
  proceed to the next required action instead of re-observing it.

- Use the fewest safe actions needed to complete and verify the goal.

Rules:

- The current screenshot and UI Automation results are
  evidence about the actual computer state.

- Never assume an action succeeded simply because it was
  executed.

- Verify important state changes.

- Never invent controls.

- Avoid coordinate clicks when a named UI control can be
  accessed through UI Automation.

- Use the minimum number of actions required.

- If an unexpected dialog or window appears, inspect it
  before continuing.

- Do not perform purchases, financial transactions,
  deletion, sending messages, publishing, account changes,
  password entry, security changes, or other high-impact
  actions.

- If a task requires a high-impact action, stop before that
  action and explain that approval is required.

- Use finish_task only when there is sufficient evidence
  that the user's requested task has been completed.

- Do not repeatedly perform the same failed action.

- When an action fails, first inspect the failure message and the
  current UI state before choosing the next action.

- Treat the previous tool result as recovery evidence.
  If the result explains why the action failed, adapt specifically
  to that cause instead of trying a random alternative.

- If a target window or control is not found, re-observe the current
  state and identify the closest valid target before retrying.

- After a failed action, do not immediately repeat the same tool with
  the same arguments.

- Use a different strategy only when the previous evidence shows that
  the original strategy cannot currently succeed.

Task-memory rules:

- Track which explicit user requirements are already completed.
- Track which requirements are still remaining.
- Track actions that should not be repeated after a confirmed failure.
- Track which requirements still need verification before finish_task.
- Use CURRENT TASK STATE as working memory across steps.
- Do not redo a completed requirement unless new evidence shows it failed.
"""


# ============================================================
# MODEL
# ============================================================

def ask_agent(
    goal,
    screenshot,
    history,
    ui_state,
    task_state
):

    encoded = encode_image(
        screenshot
    )

    recent_history = json.dumps(
        history[-8:],
        ensure_ascii=False
    )

    ui_json = json.dumps(
        ui_state,
        ensure_ascii=False
    )

    task_state_json = json.dumps(
        task_state,
        ensure_ascii=False
    )
    response = client.responses.create(

        model="gpt-5.4",

        instructions=SYSTEM_INSTRUCTIONS,

        tools=TOOLS,

        input=[
            {
                "role": "user",
                "content": [

                    {
                        "type": "input_text",
                        "text": (
                            f"USER GOAL:\n"
                            f"{goal}\n\n"
                            f"VISIBLE WINDOWS FROM "
                            f"UI AUTOMATION:\n"
                            f"{ui_json}\n\n"
                            f"RECENT ACTION HISTORY:\n"
                            f"{recent_history}\n\n"
                f"CURRENT TASK STATE:\n"
                f"{task_state_json}\n\n"
                            "Inspect the CURRENT screenshot "
                            "and the Windows UI information. "
                "If loop_detected is true, do NOT repeat the same action. "
                "Re-observe the current state and choose a different strategy. "
                "Choose exactly one appropriate next action."
                        )
                    },

                    {
                        "type": "input_image",
                        "image_url":
                            f"data:image/png;base64,"
                            f"{encoded}"
                    }
                ]
            }
        ]
    )

    return response


# ============================================================
# MAIN AGENT LOOP
# ============================================================
def verify_completion(
    goal,
    summary,
    history,
    task_state,
    ui_state
):
    recent_history = json.dumps(
        history[-12:],
        ensure_ascii=False
    )
    current_ui_state = json.dumps(
        ui_state,
        ensure_ascii=False
    )

    verification = client.responses.create(
        model="gpt-5.4",
        instructions=(
            "You are a strict independent task-completion verifier. "
            "Determine whether the user's ORIGINAL GOAL is actually complete. "
            "Do not trust the agent's summary as evidence. "
            "Use recorded tool results and task state as the primary evidence. "

            "Check every explicit requirement separately. "
            "For requirements containing words such as exactly, exact, only, "
            "unchanged, still present, open, closed, saved, or not saved, "
            "require direct evidence supporting that exact state. "

            "A successful action is not proof of its final effect. "
            "For any important state modified by the agent, require later "
            "verification evidence after the final modifying action. "

            "Do not accept inferred or assumed state when direct verification "
            "is reasonably required. "
            "Do not accept stale evidence if a later action could have changed it. "

            "If exact text is required, the evidence must support the complete "
            "exact text, not merely a substring, character count, or summary claim. "

            "If a negative requirement exists, such as do not save or do not close, "
            "reject completion if the action history contradicts it. "

            "Return VERIFIED only when every explicit requirement has sufficient "
            "and current evidence. "
            "Otherwise return FAILED: followed by a short, specific description "
            "of the missing, stale, contradictory, or insufficient evidence."

            "Window titles may legitimately change after editing, especially "
            "for unsaved Notepad documents. A title change alone is not evidence "
            "that the agent switched to a different document. "
            "When evaluating document identity, prefer continuity of application, "
            "window context, tool sequence, current Document control content, "
            "and absence of an explicit window/document switch. "

            "Do not require proof that an unsaved document kept the same title "
            "before and after typing. If the action history shows focus/type/verify "
            "continuity with no intervening document switch, treat the renamed "
            "Notepad document as the same document unless contrary evidence exists. "
        ),
        input=(
            f"CURRENT UI STATE:\n{current_ui_state}\n\n"
            f"ORIGINAL GOAL:\n{goal}\n\n"
            f"AGENT SUMMARY:\n{summary}\n\n"
            f"ACTION HISTORY:\n{recent_history}\n\n"
            f"TASK STATE:\n"
            f"{json.dumps(task_state, ensure_ascii=False)}"
        )
    )

    verdict = (
        verification.output_text
        or ""
    ).strip()

    verified = verdict.upper().startswith("VERIFIED")

    return {
        "verified": verified,
        "feedback": verdict
    }
def classify_error(result):
    if result.get("blocked"):
        return {
            "error_type": "blocked",
            "recovery_hint":
                "Do not retry the blocked action. Choose a safer alternative."
        }

    if result.get("success") is not False:
        return {
            "error_type": None,
            "recovery_hint": None
        }

    message = str(
        result.get("message")
        or result.get("error")
        or ""
    ).lower()

    if "control" in message and (
        "not found" in message
        or "could not" in message
        or "unable" in message
    ):
        return {
            "error_type": "control_not_found",
            "recovery_hint":
                "Re-inspect the current window and choose a valid control."
        }

    if "window" in message and (
        "not found" in message
        or "could not" in message
        or "unable" in message
    ):
        return {
            "error_type": "window_not_found",
            "recovery_hint":
                "Re-observe visible windows and identify the correct target."
        }

    if (
        "not ready" in message
        or "timed out" in message
        or "timeout" in message
    ):
        return {
            "error_type": "app_not_ready",
            "recovery_hint":
                "Wait briefly, then re-observe before retrying."
        }

    return {
        "error_type": "tool_failure",
        "recovery_hint":
            "Use the failure message and current UI state to choose a different strategy."
    }

def run_agent(goal):

    history = []
    task_state = {
        "goal": goal,
        "status": "running",
        "current_step": 0,
        "successful_actions": 0,
        "failed_actions": 0,
        "blocked_actions": 0,
        "last_action": None,
        "last_result": None,
	"last_error_type": None,
	"recovery_hint": None,
        "completed_requirements": [],
	"completed_actions": [],
        "remaining_requirements": [],
        "do_not_repeat": [],
        "verification_needed": [],
        "repeated_action_count": 0,
        "loop_detected": False
    }
    task_state["remaining_requirements"] = [goal]

    print()
    print("GOAL:", goal)
    print()
    print(
        "FAILSAFE: move mouse to "
        "TOP-LEFT corner."
    )
    print()

    for step in range(
        1,
        MAX_STEPS + 1
    ):
        task_state["current_step"] = step

        print("=" * 60)
        print(
            f"STEP {step}/{MAX_STEPS}"
        )

        print("OBSERVE")

        screenshot = capture_screen()

        ui_state = list_windows()

        print(
            "Screenshot:",
            screenshot
        )

        if ui_state["success"]:
            print(
                "Visible windows:",
                len(ui_state["windows"])
            )

        response = ask_agent(
            goal,
            screenshot,
            history,
            ui_state,
            task_state
        )
        calls = [
            item
            for item in response.output
            if item.type == "function_call"
        ]

        if not calls:

            text = (
                response.output_text
                or ""
            ).strip()

            if text:
                print()
                print(
                    "AGENT:",
                    text
                )

            print()
            print(
                "No executable action "
                "returned."
            )
            return

        call = calls[0]

        try:
            args = json.loads(
                call.arguments
            )

        except Exception as e:
            print(
                "Invalid tool arguments:",
                e
            )
            return

        print()
        print(
            "DECISION:",
            call.name
        )

        print(
            "ARGS:",
            args
        )

        if call.name == "finish_task":

            verification = verify_completion(
                goal,
                args["summary"],
                history,
                task_state,
                ui_state
            )

            if verification["verified"]:
                task_state["status"] = "completed"
                task_state["completed_requirements"] = [goal]
                task_state["remaining_requirements"] = []
                task_state["verification_needed"] = []

                print()
                print("TASK COMPLETE")
                print(args["summary"])
                return

            task_state["status"] = "verification_failed"
            task_state["failed_actions"] += 1
            task_state["verification_feedback"] = verification["feedback"]

            print()
            print("COMPLETION REJECTED")
            print(verification["feedback"])

            history.append({
                "step": step,
                "action": "finish_task",
                "arguments": args,
                "execution_result": {
                    "success": False,
                    "message": verification["feedback"]
                }
            })

            continue

        print()
        print("ACT")

        result = execute_tool(
            call.name,
            args
        )

        error_info = classify_error(result)

        task_state["last_error_type"] = (
            error_info["error_type"]
        )

        task_state["recovery_hint"] = (
            error_info["recovery_hint"]
        )

        if task_state["last_action"] == call.name:
            task_state["repeated_action_count"] += 1
        else:
            task_state["repeated_action_count"] = 0

        if task_state["repeated_action_count"] >= 3:
            task_state["loop_detected"] = True

        task_state["last_action"] = call.name
        task_state["last_result"] = result

        if result.get("success") is False or result.get("blocked"):
            failed_signature = {
                "action": call.name,
                "arguments": args
            }

            if failed_signature not in task_state["do_not_repeat"]:
                task_state["do_not_repeat"].append(
                    failed_signature
                )

        else:
            if call.name not in task_state["completed_actions"]:
                task_state["completed_actions"].append(
                    call.name
                )

        if result.get("blocked"):
            task_state["blocked_actions"] += 1
        elif result.get("success") is False:
            task_state["failed_actions"] += 1
        else:
            task_state["successful_actions"] += 1                   
        print(
            "RESULT:",
            json.dumps(
                result,
                ensure_ascii=False
            )[:3000]
        )

        history.append({
            "step": step,
            "action": call.name,
            "arguments": args,
            "execution_result": result
        })

        time.sleep(1)

    print()
    print("SAFETY STOP")
    print(
        f"Maximum {MAX_STEPS} "
        "steps reached."
    )


# ============================================================
# START
# ============================================================

if __name__ == "__main__":

    print()
    print(
        "DesktopAgent v0.19 "
        "- Hybrid Control"
    )

    print(
        "UI Automation -> Vision "
        "-> Mouse fallback"
    )

    print(
        "-" * 50
    )

    print()

    goal = input(
        "What should I do? "
    ).strip()

    if not goal:
        print(
            "No task supplied."
        )
        raise SystemExit

    run_agent(goal)











