pub fn message(name: &str) -> String {
    format!("Hello, {name} from the Bazel remote-cache workshop")
}

#[cfg(test)]
mod tests {
    use super::message;

    #[test]
    fn formats_message() {
        assert_eq!(
            message("workshop"),
            "Hello, workshop from the Bazel remote-cache workshop",
        );
    }
}
