FROM postgres:19.0
RUN apt-get update -qq && apt-get install --no-install-recommends -y python3 && rm -rf /var/lib/apt/lists/*
COPY worker.py /worker.py
ENTRYPOINT ["python3", "/worker.py"]
HEALTHCHECK --interval=60s --timeout=5s --start-period=120s CMD python3 -c "import json,datetime,pathlib; s=json.loads(pathlib.Path('/backups/status.json').read_text()); assert (datetime.datetime.now(datetime.timezone.utc)-datetime.datetime.fromisoformat(s['heartbeat'])).total_seconds()<300; assert all(s.get(k,{}).get('ok',False) for k in ('app','database'))"
