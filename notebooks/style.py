"""Shared chart style (reference palette from the dataviz method, light mode)."""
import matplotlib as mpl
BLUE, ORANGE, GRAY, TEXT, TEXT2 = "#257de0", "#f47230", "#9c9c9c", "#191919", "#666666"
SEQ = ["#cce3fd", "#9dc8f7", "#6aabf1", "#338ced", "#2370cd", "#1757ac", "#0e3d7e"]
def apply():
    mpl.rcParams.update({
        "figure.dpi": 110, "savefig.dpi": 200, "savefig.bbox": "tight",
        "font.size": 10, "text.color": TEXT, "axes.labelcolor": TEXT2,
        "axes.edgecolor": "#d0d0d0", "axes.spines.top": False, "axes.spines.right": False,
        "xtick.color": TEXT2, "ytick.color": TEXT2, "axes.grid": True, "grid.color": "#ececec",
        "grid.linewidth": 0.8, "axes.axisbelow": True, "axes.titleweight": "bold",
        "axes.titlesize": 11, "axes.titlelocation": "left", "legend.frameon": False,
    })
