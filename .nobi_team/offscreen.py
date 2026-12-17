import os,sys,tempfile
sandbox=tempfile.TemporaryDirectory(prefix="nobi-offscreen-")
os.environ["NOBI_TEAM_TEST_DATA"]=sandbox.name
os.environ['QT_QPA_PLATFORM']='offscreen'
from pathlib import Path
from PySide6.QtGui import QFont
from PySide6.QtWidgets import QApplication
import gui,usage_ui
app=QApplication([])
assert app.platformName()=="offscreen"
app.setStyle("Fusion")
app.setFont(QFont("Microsoft YaHei UI",10))
win=gui.MainWindow()
dest=Path(sys.argv[1]);dest.mkdir(exist_ok=True)
win.resize(1240,812)
win.show()
def save(name, obj=win):
    for _ in range(6):app.processEvents()
    assert obj.grab().save(str(dest/(name+".png")))
    print(name,obj.width(),obj.height())
assert win.dark
save("工作台")
win.navigate(True)
save("经验库")
win.show_usage()
assert win.usage,win.usage_btn.toolTip()
win.usage.refresh()
save("用量统计")
for flag in (True,False):
    dlg=usage_ui.Settings(win.usage,flag)
    dlg.show()
    save('计费参数' if flag else '用量管理',dlg)
    dlg.close()
win.set_theme(False)
win.refresh()
save("浅色统计")
win.navigate(False)
save("浅色模式")
win.set_theme(True)
win.resize(800,560)
win.show_usage()
save("紧凑")
win.close()
assert gui.logo(128,True).save(str(dest/"team.ico"),"ICO")
