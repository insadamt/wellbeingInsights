"""Stand-in helper for the queue check: answers, dies, talks nonsense or hangs, as the request says."""
import json
import sys
import time

request = json.load(sys.stdin)
if request["operation"] == "die":
    sys.exit(3)
if request["operation"] == "babble":
    print("Traceback: no JSON here")
elif request["operation"] == "hang":
    time.sleep(20)
else:
    print(json.dumps({"ok": request.get("ok", True), "error": "refused", "result": request.get("say")}))
