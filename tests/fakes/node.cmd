@echo off
>>"%FAKE_LOG%" echo node %*
if defined FAKE_NODE (echo %FAKE_NODE%) else (echo v22.0.0)
