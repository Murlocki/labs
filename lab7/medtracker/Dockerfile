FROM murlocki/medtracker:lab5@sha256:e0e9b5117b16c22912b935907ebb01b511156c533e62afc3c41e34cfaa0f6f03
ARG BUILD_SHA=manual
LABEL org.opencontainers.image.revision=$BUILD_SHA
WORKDIR /app
# Reuse installed dependencies; always deliver the current project source.
COPY lab2/medtracker/requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt
COPY lab2/medtracker/manage.py ./manage.py
COPY lab2/medtracker/medtracker ./medtracker
COPY lab2/medtracker/analyses ./analyses
HEALTHCHECK --interval=5s --timeout=5s --start-period=30s --retries=12 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/accounts/login/', timeout=3)"
CMD ["sh", "-c", "python manage.py migrate --noinput && exec python manage.py runserver 0.0.0.0:8000 --noreload"]
