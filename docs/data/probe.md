# 资料归属的内存推演

这是可执行的**设计样本**，只用两个独立的 SQLite 内存连接和合成字符串。没有创建项目中的正式表、打开用户文件、改动签名、联网或处理 WebKit 登录资料。不得把示例当成正式迁移脚本。范围说明见[正式库提案](storage.md)。

## 这次验证了什么

2026-12-27 在本机分别用 Python 3.15.3 / SQLite 3.55.0 和系统 Python 3.9.6 / SQLite 3.54.0 执行下方代码。两次各 27 个断言通过。两次执行同一份样本，不叠加为不同测试。

- 唯一约束与复合外键可以拒绝同站双选、错误会话归属，同时允许两个账号拥有相同远端编号。
- 当输入完全相同，提问 ID、会话顺序和版本仍然分开。没有授权的回答无法写入；精选事务回滚时不留半份正文。
- 在写入语句里复核空间、代际、档案、身份代次、会话和变更代次。切号、切回、删除和恢复后，旧写入影响的行数均为零。正常的新授权仍能写入。
- 每个内存库分别检查外键与结构完整性。正常读取只通过可见投影演示。

**边界**　这是顺序模拟，不覆盖并发线程、进程崩溃、真实账号识别、设备登记与内容库之间的协调、权限升级、加密、文件删除或外部备份。示例用一个档案代次简化身份及策略变化，只展示不可变完成版本。实际代码必须有独立的身份、策略、页面与删除检查。样本允许直接插入初始化数据；它不是生产访问控制。尤其 `selected` 的真实性必须由原生用户动作与文档核验保证，不能由网页自报。

## 重放

检查下方示例后，复制整个 shell 代码块到终端即可。要求 Python 3 标准库与支持 STRICT 的 SQLite，无需安装额外依赖。断言失败返回非零。不要把连接地址改成文件。

```sh
python3 - <<'PY'
import sqlite3

checks = []
def check(name, condition):
    if not condition:
        raise AssertionError(name)
    checks.append(name)
    print("OK", name)

def rejected(name, action):
    try:
        action()
    except sqlite3.IntegrityError:
        check(name, True)
    else:
        raise AssertionError(name)

def memory_space(space):
    c = sqlite3.connect(":memory:", isolation_level=None)
    c.execute("PRAGMA foreign_keys=ON")
    c.execute("PRAGMA temp_store=MEMORY")
    c.executescript("""
    CREATE TABLE vault (
        singleton INTEGER PRIMARY KEY CHECK(singleton=1),
        space TEXT NOT NULL, generation INTEGER NOT NULL
    ) STRICT;
    CREATE TABLE profiles (
        id TEXT PRIMARY KEY, site TEXT NOT NULL, epoch INTEGER NOT NULL,
        active INTEGER NOT NULL CHECK(active IN (0,1))
    ) STRICT;
    CREATE UNIQUE INDEX one_active ON profiles(site) WHERE active=1;
    CREATE TABLE conversations (
        id TEXT PRIMARY KEY, profile TEXT NOT NULL REFERENCES profiles(id),
        route TEXT NOT NULL, remote TEXT NOT NULL,
        revision INTEGER NOT NULL DEFAULT 1,
        trashed INTEGER NOT NULL DEFAULT 0 CHECK(trashed IN (0,1)),
        UNIQUE(profile,id), UNIQUE(profile,route,remote)
    ) STRICT;
    CREATE TABLE turns (
        id TEXT PRIMARY KEY, profile TEXT NOT NULL, thread TEXT NOT NULL,
        position INTEGER NOT NULL CHECK(position>0), prompt BLOB NOT NULL CHECK(length(prompt)>0),
        policy TEXT NOT NULL CHECK(policy IN ('questions','curated','full')),
        FOREIGN KEY(profile,thread) REFERENCES conversations(profile,id),
        UNIQUE(thread,position)
    ) STRICT;
    CREATE TRIGGER immutable_turn BEFORE UPDATE ON turns
    BEGIN SELECT RAISE(ABORT,'immutable turn'); END;
    CREATE TABLE answers (
        id TEXT PRIMARY KEY, turn TEXT NOT NULL REFERENCES turns(id),
        version INTEGER NOT NULL CHECK(version>0), body BLOB NOT NULL CHECK(length(body)>0),
        basis TEXT NOT NULL CHECK(basis IN ('full','selected')),
        UNIQUE(turn,version)
    ) STRICT;
    CREATE TRIGGER allowed_answer BEFORE INSERT ON answers
    WHEN NOT EXISTS (
        SELECT 1 FROM turns t WHERE t.id=NEW.turn
        AND ((t.policy='full' AND NEW.basis='full') OR
             (t.policy='curated' AND NEW.basis='selected'))
    ) BEGIN SELECT RAISE(ABORT,'retention scope'); END;
    CREATE TRIGGER sealed_answer BEFORE UPDATE ON answers
    BEGIN SELECT RAISE(ABORT,'new version required'); END;
    CREATE TABLE picks (answer TEXT PRIMARY KEY REFERENCES answers(id)) STRICT;
    CREATE VIEW visible AS
        SELECT t.profile,t.id,t.prompt,a.body FROM turns t
        JOIN profiles p ON p.id=t.profile
        JOIN conversations d ON d.profile=t.profile AND d.id=t.thread
        LEFT JOIN answers a ON a.turn=t.id
        WHERE p.active=1 AND d.trashed=0;
    """)
    c.execute("INSERT INTO vault VALUES(1,?,1)", (space,))
    c.executemany("INSERT INTO profiles VALUES(?,?,1,?)",
                  [("a","example",1),("b","example",0)])
    c.executemany("INSERT INTO conversations(id,profile,route,remote) VALUES(?,?,?,?)",
                  [("ca","a","chat","shared"),("cb","b","chat","shared")])
    return c

# 导入测试样本直接插入。实际异步写入需由原生端携带并在事务内重验上下文。
personal, work = memory_space("personal"), memory_space("work")
db = personal
q = "再试一次\n\n    e\u0301".encode("utf-8")
add = "INSERT INTO turns VALUES(?,?,?,?,?,?)"
for t in [("t1","a","ca",1,q,"full"), ("t2","a","ca",2,q,"curated"),
          ("t3","a","ca",3,q,"questions"), ("t4","b","cb",1,q,"full")]:
    db.execute(add,t)
rejected("同站不能同时选中两份档案",lambda: db.execute("UPDATE profiles SET active=1 WHERE id='b'"))
check("同站两个档案可持有同一远端会话号",
      db.execute("SELECT count(*) FROM conversations WHERE remote='shared'").fetchone() == (2,))
rejected("同一档案与路由下拒绝重复远端会话",
         lambda: db.execute("INSERT INTO conversations(id,profile,route,remote) VALUES('c2','a','chat','shared')"))
rejected("档案 A 不能引用档案 B 的会话", lambda: db.execute(add,("bad","a","cb",2,q,"full")))
rejected("不保存不能产生提问行", lambda: db.execute(add,("off","a","ca",4,q,"off")))
check("同文不同提交与原始字节均保留",
      db.execute("SELECT id,prompt FROM turns WHERE profile='a' ORDER BY position").fetchall()
      == [("t1",q),("t2",q),("t3",q)])
rejected("提问不能改写", lambda: db.execute("UPDATE turns SET prompt=X'41' WHERE id='t1'"))

def deliver(c, ticket, turn, reply, version, text, basis):
    # ticket = 空间、代际、档案、档案授权代次、会话、会话变更代次
    return c.execute("""
        INSERT INTO answers(id,turn,version,body,basis)
        SELECT ?,t.id,?,?,? FROM turns t
        JOIN conversations d ON d.id=t.thread AND d.profile=t.profile
        JOIN profiles p ON p.id=t.profile CROSS JOIN vault v
        WHERE t.id=? AND v.space=? AND v.generation=? AND p.id=? AND p.epoch=?
          AND d.id=? AND d.revision=? AND p.active=1 AND d.trashed=0
    """,(reply,version,text,basis,turn,*ticket)).rowcount

a = ("personal",1,"a",1,"ca",1)
body = "正文\n第二行".encode("utf-8")
# 在另一库中也准备完全相同的局部标识，验证空间检查独立生效。
work.execute(add,("t1","a","ca",1,q,"full"))
check("不同空间同一 ID 不能误写", deliver(work,a,"t1","cross",1,body,"full")==0)
check("旧代际不能写当前库", deliver(db,("personal",0,*a[2:]),"t1","old",1,body,"full")==0)
rejected("只存提问拒绝正文",lambda: deliver(db,a,"t3","x",1,body,"full"))
rejected("只存提问不能伪装成精选",lambda: deliver(db,a,"t3","x",1,body,"selected"))
rejected("精选模式拒绝普通自动落库",lambda: deliver(db,a,"t2","x",1,body,"full"))
check("原档案仍能写完整回答",deliver(db,a,"t1","v1",1,body,"full")==1)
rejected("已完成版本不能覆盖",lambda: db.execute("UPDATE answers SET body=X'42' WHERE id='v1'"))
check("重新生成须独立成版",deliver(db,a,"t1","v2",2,b"new","full")==1)

db.execute("BEGIN IMMEDIATE")
deliver(db,a,"t2","chosen",1,body,"selected")
db.execute("INSERT INTO picks VALUES('chosen')")
db.execute("ROLLBACK")
check("精选事务失败时正文和标记一起回滚",
      db.execute("SELECT count(*) FROM answers WHERE turn='t2'").fetchone()==(0,) and
      db.execute("SELECT count(*) FROM picks").fetchone()==(0,))
db.execute("BEGIN IMMEDIATE")
deliver(db,a,"t2","chosen",1,body,"selected")
db.execute("INSERT INTO picks VALUES('chosen')")
db.execute("COMMIT")
db.execute("DELETE FROM picks WHERE answer='chosen'")
check("取消精选仍保留原文",db.execute("SELECT body FROM answers WHERE id='chosen'").fetchone()==(body,))

db.execute("BEGIN IMMEDIATE")
db.execute("UPDATE profiles SET active=0,epoch=epoch+1 WHERE id='a'")
db.execute("UPDATE profiles SET active=1 WHERE id='b'")
db.execute("COMMIT")
check("换号撤销旧写入",deliver(db,a,"t1","late",3,body,"full")==0)
check("可见集合只含选中档案",db.execute("SELECT id FROM visible").fetchall()==[("t4",)])
db.execute("BEGIN IMMEDIATE")
db.execute("UPDATE profiles SET active=0,epoch=epoch+1 WHERE id='b'")
db.execute("UPDATE profiles SET active=1 WHERE id='a'")
db.execute("COMMIT")
check("切回原档案也不能复活旧任务",deliver(db,a,"t1","later",3,body,"full")==0)
new_a = ("personal",1,"a",2,"ca",1)
check("新授权可继续写入",deliver(db,new_a,"t1","v3",3,body,"full")==1)
db.execute("UPDATE conversations SET trashed=1,revision=revision+1 WHERE id='ca'")
check("废纸篓不进入普通读取",db.execute("SELECT count(*) FROM visible").fetchone()==(0,))
check("移除后迟到写入被拒绝",deliver(db,new_a,"t1","lost",4,body,"full")==0)
db.execute("UPDATE conversations SET trashed=0,revision=revision+1 WHERE id='ca'")
check("撤销后仍不能写入旧回执",deliver(db,new_a,"t1","ghost",4,body,"full")==0)
check("恢复后原始版本与顺序仍可读",
      db.execute("SELECT body FROM answers WHERE turn='t1' ORDER BY version").fetchall()
      ==[(body,),(b"new",),(body,)])
for c in [personal,work]:
    check("关系和文件结构检查",c.execute("PRAGMA foreign_key_check").fetchall()==[]
          and c.execute("PRAGMA integrity_check").fetchall()==[("ok",)])
    c.close()
print("PASS",len(checks))
PY
```
