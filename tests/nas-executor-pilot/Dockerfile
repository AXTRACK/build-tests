FROM scratch
COPY --chmod=0555 probe /probe
USER 1033:1033
ENTRYPOINT ["/probe"]
CMD ["serve"]
