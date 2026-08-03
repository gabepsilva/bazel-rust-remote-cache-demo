use greeting::message;

#[test]
fn formats_message() {
    assert_eq!(
        message("workshop"),
        "Hello, workshop from the Bazel remote-cache workshop",
    );
}

