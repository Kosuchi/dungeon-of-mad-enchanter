"""One background download with progress.

Both downloads use it: the Ollama program and the model files. The page reads
state, percent, done_gb, total_gb, status and error.
"""

import threading


class Job:
    def __init__(self):
        self.tag = ""
        self.state = "idle"  # idle, running, done, failed
        self.percent = 0
        self.done_gb = 0.0
        self.total_gb = 0.0
        self.status = ""
        self.error = ""

    def _reset(self, tag):
        self.tag = tag
        self.state = "running"
        self.percent = 0
        self.done_gb = 0.0
        self.total_gb = 0.0
        self.status = ""
        self.error = ""

    def progress(self, done, total):
        self.done_gb = round(done / 1e9, 2)
        if total:
            self.total_gb = round(total / 1e9, 2)
            self.percent = int(100 * done / total)

    def start(self, work, tag=""):
        """Run work(job) in a thread. Returns the first state."""
        if self.state == "running":
            raise RuntimeError("A download is already running.")
        self._reset(tag)

        def run():
            try:
                work(self)
            except Exception as err:  # a bad network or a full disk must show on the page
                self.state = "failed"
                self.error = str(err)[:200]
            else:
                self.state = "done"
                self.percent = 100

        threading.Thread(target=run, daemon=True).start()
        return self.as_dict()

    def as_dict(self):
        return {
            "tag": self.tag,
            "state": self.state,
            "percent": self.percent,
            "done_gb": self.done_gb,
            "total_gb": self.total_gb,
            "status": self.status,
            "error": self.error,
        }
