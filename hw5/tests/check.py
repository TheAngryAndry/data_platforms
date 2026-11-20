"""Exercise the real Prefect flow with isolated cluster client executables."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def executable(path, source):
    path.write_text(source)
    path.chmod(0o755)


with tempfile.TemporaryDirectory(prefix="hw5-check-") as directory:
    tmp = Path(directory)
    home = tmp / "hw5"
    shutil.copytree(ROOT, home, ignore=shutil.ignore_patterns(".venv", "runtime", "__pycache__"))
    clients = tmp / "clients"
    clients.mkdir()
    calls = tmp / "calls"
    env = dict(os.environ, PATH=f"{clients}:{os.environ['PATH']}", CHECK_DIR=str(tmp))
    executable(clients / "ssh", '''#!/usr/bin/env bash
set -eu
command=${!#}
echo "$command" >> "$CHECK_DIR/calls"
if [[ $command == *'tar -xzf'* ]]; then cat > "$CHECK_DIR/upload.tar.gz"; fi
if [[ ${FAIL_UPLOAD:-0} == 1 ]]; then exit 42; fi
if [[ -n ${FAIL_STAGE:-} && $command == *"$FAIL_STAGE"* ]]; then exit 42; fi
''')
    subprocess.run(["bash", str(home / "scripts/deploy.sh")], env=env, check=True)
    commands = calls.read_text().splitlines()
    assert len(commands) == 6, commands
    for command, stage in zip(commands[1:5], (
        "deploy-hdfs-edge.sh", "deploy-yarn-edge.sh", "deploy-hive-edge.sh", "run-partitioned-sales.sh"
    )):
        assert "hw5" in command and stage in command, commands
    assert all("hw5" in command and "hw4" not in command for command in commands), commands
    with tarfile.open(tmp / "upload.tar.gz") as archive:
        names = set(archive.getnames())
    required = {str(p.relative_to(home)) for p in home.rglob("*") if p.is_file()
                and "tests" not in p.parts and p.name != "verification.txt"}
    assert required <= names, required - names
    calls.write_text("")
    result = subprocess.run(["bash", str(home / "scripts/deploy.sh")],
                            env=dict(env, FAIL_UPLOAD="1"))
    assert result.returncode == 42
    assert len(calls.read_text().splitlines()) == 1
    for stage, count in (("deploy-hdfs-edge.sh", 2), ("deploy-yarn-edge.sh", 3),
                         ("deploy-hive-edge.sh", 4), ("run-partitioned-sales.sh", 5)):
        calls.write_text("")
        result = subprocess.run(["bash", str(home / "scripts/deploy.sh")],
                                env=dict(env, FAIL_STAGE=stage))
        assert result.returncode == 42
        assert len(calls.read_text().splitlines()) == count
    # Exercise the exact remote command; failed installation must prevent loading/running.
    for filename in ("install-prefect.sh", "load-data.sh", "run-flow.sh"):
        script = home / "scripts" / filename
        script.write_text(f'echo {filename} >> "$CHECK_DIR/stages"\n'
                          + ("exit 42\n" if filename == "install-prefect.sh" else ""))
    remote = commands[-1].replace("~/data-platforms/hw5", str(home))
    result = subprocess.run(["bash", "-c", remote], env=env)
    assert result.returncode == 42
    assert (tmp / "stages").read_text().splitlines() == ["install-prefect.sh"]
    print("PASS: deployment archive and stop on upload/installation failure")

    # The real clients are not called: these executables record arguments and simulate errors.
    bin_dir = tmp / "cluster/bin"
    bin_dir.mkdir(parents=True)
    stub = '''#!INTERPRETER
import json, os
from pathlib import Path
import sys
command = Path(sys.argv[0]).name
with open(os.environ['CHECK_TRACE'], 'a') as stream:
    stream.write(json.dumps([command, *sys.argv[1:]]) + '\\n')
failure = os.environ.get('CHECK_FAILURE', '')
if command == 'hdfs' and failure == 'hdfs': sys.exit(12)
if command == 'spark-submit':
    assert sys.argv[sys.argv.index('--master') + 1] == 'yarn'
    assert sys.argv[sys.argv.index('--deploy-mode') + 1] == 'cluster'
    assert 'spark.yarn.submit.waitAppCompletion=true' in sys.argv
    print('application_0000000000000_0001 (test double)')
    if failure == 'spark': sys.exit(13)
if command == 'beeline':
    if '-f' in sys.argv:
        if failure == 'ddl': sys.exit(14)
    else:
        expected = Path(os.environ['CHECK_EXPECTED']).read_text()
        print(expected.replace('1660.00', '0.00') if failure == 'result' else expected, end='')
'''.replace("INTERPRETER", sys.executable)
    for name in ("hdfs", "yarn", "spark-submit", "beeline"):
        executable(bin_dir / name, stub)
    os.environ.update(
        HADOOP_HOME=str(bin_dir.parent), HIVE_HOME=str(bin_dir.parent),
        SPARK_HOME=str(bin_dir.parent), CHECK_TRACE=str(tmp / "trace"),
        CHECK_EXPECTED=str(ROOT / "data/expected.tsv"),
        PREFECT_HOME=str(tmp / "prefect"), PREFECT_SERVER_ANALYTICS_ENABLED="false",
        PREFECT_MEMO_STORE_PATH=str(tmp / "memo_store.toml"),
        PREFECT_LOGGING_LEVEL="CRITICAL", PREFECT_API_KEY="",
    )
    from prefect.testing.utilities import prefect_test_harness

    spec = importlib.util.spec_from_file_location("hw5_flow", ROOT / "flow.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    # Point subprocesses at the unchanged source scripts; only client paths are replaced.
    with prefect_test_harness(server_startup_timeout=90):
        for failure in ("", "", "hdfs", "spark", "ddl", "result"):
            os.environ["CHECK_FAILURE"] = failure
            (tmp / "trace").write_text("")
            state = module.daily_sales(return_state=True)
            trace = [json.loads(line) for line in (tmp / "trace").read_text().splitlines()]
            if not failure:
                assert state.is_completed(), state
                assert [item[0] for item in trace] == [
                    "hdfs", "yarn", "spark-submit", "beeline", "beeline"], trace
            else:
                assert state.is_failed(), (failure, state)
                expected_lengths = {"hdfs": 1, "spark": 3, "ddl": 4, "result": 5}
                assert len(trace) == expected_lengths[failure], trace
    print("PASS: real Prefect flow, repeat without cache, HDFS/Spark/DDL/result failure propagation")

    # Exercise the entrypoint too: automatic API startup, flock, tee and pipefail.
    shutil.copy2(ROOT / "scripts/run-flow.sh", home / "scripts/run-flow.sh")
    (home / ".venv").symlink_to(Path(sys.executable).parent.parent, target_is_directory=True)
    for failure in ("", "spark"):
        result = subprocess.run(
            ["bash", str(home / "scripts/run-flow.sh")],
            env=dict(os.environ, CHECK_FAILURE=failure, PREFECT_LOGGING_LEVEL="INFO"),
            capture_output=True, text=True, timeout=180,
        )
        assert (result.returncode == 0) == (not failure), result.stdout + result.stderr
        assert "Error emitting event" not in result.stdout + result.stderr
        assert "Service 'EventsWorker' failed" not in result.stdout + result.stderr
    assert list((home / "runtime").glob("flow-*.log"))
    print("PASS: run-flow.sh starts local API, saves log and preserves flow failure exit status")
